using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Net.WebSockets;
using System.Security.Principal;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;

// Only the installed launcher waits between jobs. PowerShell owns startup,
// release validation and outstanding jobs, then hands back an idle page.
internal static class IdleMonitor
{
    private const string Probe =
        "location.origin !== 'https://xpui.app.spotify.com' || !window.__spotifyJsRunner || !window.izify ? 'reload' : " +
        "window.__izifyDownloadBridge?.heartbeat?.() || window.__izifyUpdates?.pending ? 'work' : " +
        "document.hidden ? 'hidden' : 'idle'";

    [StructLayout(LayoutKind.Sequential)]
    private struct MemoryStatus
    {
        public uint length, load;
        public ulong total, available, totalPageFile, availablePageFile, totalVirtual, availableVirtual, extended;
    }

    [DllImport("kernel32.dll")]
    private static extern bool GlobalMemoryStatusEx(ref MemoryStatus status);

    // Private bytes indicate growth, not resident RAM. No working set trimming,
    // page reloads, or forced collections. The renderer releases only Izify resources.
    internal sealed class MemoryWatch
    {
        private long baseline;
        private int consecutive;
        internal bool Observe(long bytes, uint systemLoad)
        {
            if (bytes <= 0) { consecutive = 0; return false; }
            if (baseline == 0 || bytes < baseline) baseline = bytes;
            bool elevated = bytes - baseline >= Math.Max(128L << 20, baseline / 4);
            consecutive = elevated ? Math.Min(2, consecutive + 1) : 0;
            return systemLoad >= 85 || consecutive >= 2;
        }

        internal bool Sample()
        {
            Process[] clients = null;
            try
            {
                var status = new MemoryStatus();
                status.length = (uint)Marshal.SizeOf(typeof(MemoryStatus));
                uint load = GlobalMemoryStatusEx(ref status) ? status.load : 0;
                clients = Process.GetProcessesByName("Spotify");
                long bytes = 0;
                foreach (Process client in clients)
                    if (client.SessionId == Session) bytes += client.PrivateMemorySize64;
                return Observe(bytes, load);
            }
            catch (Exception) { return false; } // A renderer may exit during enumeration.
            finally { if (clients != null) foreach (Process client in clients) client.Dispose(); }
        }
        private readonly int Session;
        internal MemoryWatch() { using (Process self = Process.GetCurrentProcess()) Session = self.SessionId; }
    }

    private static ArraySegment<byte> MakeProbe(JavaScriptSerializer json, bool? pressure)
    {
        string expression = Probe;
        if (pressure.HasValue)
            expression = "(()=>{const state=(" + Probe + ");if(state==='hidden'){try{window.__izifyMaintain?.(" +
                (pressure.Value ? "true" : "false") + ");}catch{}}return state})()";
        return new ArraySegment<byte>(Encoding.UTF8.GetBytes(json.Serialize(new {
            id = 1, method = "Runtime.evaluate", @params = new { expression, returnByValue = true }
        })));
    }

    private sealed class Reply
    {
        public int id { get; set; }
        public Reply result { get; set; }
        public string value { get; set; }
    }

    private static bool SpotifyRunning()
    {
        Process[] processes = Process.GetProcessesByName("Spotify");
        foreach (Process item in processes) item.Dispose();
        return processes.Length > 0;
    }

    private static string RunWorker(string root, string previous, bool fallback)
    {
        ProcessStartInfo info = IzifyLauncher.PowerShell(root, "run.ps1",
            fallback ? " -Monitor" : " -Monitor -Worker");
        info.EnvironmentVariables["IZIFY_RESUME"] = previous;
        info.RedirectStandardOutput = true;
        using (Process worker = Process.Start(info))
        {
            string handoff = "", line;
            while ((line = worker.StandardOutput.ReadLine()) != null)
                if (line.StartsWith("IZIFY_IDLE|", StringComparison.Ordinal)) handoff = line;
            worker.WaitForExit();
            if (worker.ExitCode != 0) throw new IOException("Background worker exited unexpectedly.");
            return handoff;
        }
    }

    private static Reply Receive(ClientWebSocket socket, JavaScriptSerializer json, byte[] buffer, CancellationToken token)
    {
        int count = 0;
        WebSocketReceiveResult message;
        do
        {
            if (count == buffer.Length) throw new IOException("Unexpected monitor response size.");
            message = socket.ReceiveAsync(new ArraySegment<byte>(buffer, count, buffer.Length - count), token).GetAwaiter().GetResult();
            if (message.MessageType != WebSocketMessageType.Text) throw new IOException("Spotify page closed.");
            count += message.Count;
        } while (!message.EndOfMessage);
        return json.Deserialize<Reply>(Encoding.UTF8.GetString(buffer, 0, count));
    }

    private static void WaitForWork(string root, string handoff)
    {
        string[] fields = handoff.Split('|');
        long ticks;
        if (fields.Length != 7 || !long.TryParse(fields[2], out ticks) ||
            !fields[1].StartsWith("ws://127.0.0.1:9222/devtools/page/", StringComparison.Ordinal))
            throw new InvalidDataException("Invalid idle handoff.");
        var endpoint = new Uri(fields[1]);
        var deadline = new DateTime(ticks, DateTimeKind.Utc);
        string version = Path.Combine(root, "VERSION");
        DateTime installed = File.GetLastWriteTimeUtc(version);
        var json = new JavaScriptSerializer();
        var watch = new MemoryWatch();
        // A single outstanding request lets us reuse the serialized messages.
        var normal = MakeProbe(json, null);
        var maintain = MakeProbe(json, false);
        var pressure = MakeProbe(json, true);
        byte[] buffer = new byte[16384];
        using (var socket = new ClientWebSocket())
        using (var timeout = new CancellationTokenSource())
        {
            socket.Options.Proxy = null;
            timeout.CancelAfter(5000);
            socket.ConnectAsync(endpoint, timeout.Token).GetAwaiter().GetResult();
            int tick = 0;
            bool hidden = false;
            while (DateTime.UtcNow < deadline)
            {
                if (tick % 8 == 0 && File.GetLastWriteTimeUtc(version) != installed) return;
                var request = normal;
                if (tick++ % 15 == 0)
                {
                    bool elevated = watch.Sample();
                    if (hidden) request = elevated ? pressure : maintain;
                }
                timeout.CancelAfter(5000);
                socket.SendAsync(request, WebSocketMessageType.Text, true, timeout.Token).GetAwaiter().GetResult();
                Reply response;
                do { response = Receive(socket, json, buffer, timeout.Token); } while (response.id != 1);
                if (response.result == null || response.result.result == null) return;
                hidden = response.result.result.value == "hidden";
                if (!hidden && response.result.result.value != "idle") return;
                Thread.Sleep(2000);
            }
        }
    }

    internal static int Run(string root)
    {
        string name = @"Local\Izify.Monitor." + WindowsIdentity.GetCurrent().User.Value;
        using (var mutex = new Mutex(false, name))
        {
            try { if (!mutex.WaitOne(0)) return 0; }
            catch (AbandonedMutexException) { }
            string handoff = "";
            int failures = 0;
            try
            {
                while (true)
                {
                    if (!SpotifyRunning())
                    {
                        handoff = ""; failures = 0;
                        Thread.Sleep(2000);
                        continue;
                    }
                    try
                    {
                        handoff = RunWorker(root, handoff, false);
                        if (handoff.Length == 0) { Thread.Sleep(2000); continue; }
                        WaitForWork(root, handoff);
                        failures = 0;
                    }
                    catch (Exception)
                    {
                        if (SpotifyRunning() && ++failures >= 3) break;
                        Thread.Sleep(2000);
                    }
                }
            }
            finally { mutex.ReleaseMutex(); }
        }
        // Older Windows installations can still use the full PowerShell loop.
        RunWorker(root, "", true);
        return 0;
    }
}
