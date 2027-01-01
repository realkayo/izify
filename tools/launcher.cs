using System;
using System.Diagnostics;
using System.IO;
using System.Text;

// Windows subsystem: opening the Spotify shortcut never creates a terminal.
internal static class IzifyLauncher
{
    private static string Quote(string value)
    {
        var result = new StringBuilder("\"");
        int slashes = 0;
        foreach (char character in value)
        {
            if (character == '\\') { slashes++; continue; }
            if (character == '"') { result.Append('\\', slashes * 2 + 1); result.Append(character); }
            else { result.Append('\\', slashes); result.Append(character); }
            slashes = 0;
        }
        result.Append('\\', slashes * 2); result.Append('"');
        return result.ToString();
    }

    internal static ProcessStartInfo PowerShell(string root, string script, string options)
    {
        return new ProcessStartInfo {
            FileName = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "WindowsPowerShell\\v1.0\\powershell.exe"),
            Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File " + Quote(Path.Combine(root, script)) + options,
            WorkingDirectory = root, UseShellExecute = false, CreateNoWindow = true, WindowStyle = ProcessWindowStyle.Hidden
        };
    }

    [STAThread]
    private static int Main(string[] args)
    {
        string root = AppDomain.CurrentDomain.BaseDirectory;
        try
        {
            if (args.Length == 1 && args[0] == "--monitor") return IdleMonitor.Run(root);
            string script = Path.Combine(root, "launch.ps1");
            var arguments = new StringBuilder();
            foreach (string argument in args) { arguments.Append(' '); arguments.Append(Quote(argument)); }
            using (Process child = Process.Start(PowerShell(root, "launch.ps1", arguments.ToString())))
            {
                if (child == null) return 1;
                child.WaitForExit();
                if (child.ExitCode != 0)
                {
                    // An error console is explicitly requested; do not retry Spotify.
                    Process.Start(new ProcessStartInfo {
                        FileName = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "WindowsPowerShell\\v1.0\\powershell.exe"),
                        Arguments = "-NoProfile -ExecutionPolicy Bypass -NoExit -File " + Quote(script) + " -ShowError",
                        WorkingDirectory = root, UseShellExecute = false,
                        CreateNoWindow = false, WindowStyle = ProcessWindowStyle.Normal
                    });
                    return child.ExitCode;
                }
            }
            return 0;
        }
        catch (Exception error)
        {
            File.AppendAllText(Path.Combine(root, "auto-start.log"), DateTime.UtcNow.ToString("s") + " " + error.Message + Environment.NewLine);
            return 1;
        }
    }
}
