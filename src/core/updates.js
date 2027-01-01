/* The desktop monitor owns network requests. This view only queues two actions. */
(() => {
  const M = window.__izifyModules;
  M.createUpdates = ({layer, version, save, toast}) => {
    const key = 'izify:updates:ignored';
    const notice = document.createElement('aside');
    notice.className = 'update-notice';
    notice.hidden = true;
    notice.setAttribute('aria-label', 'Izify update');
    notice.innerHTML = `<div class="update-message">
      <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3v12m-5-5 5 5 5-5M4 15v4a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-4"/></svg>
      <div role="status"><strong></strong><p></p></div></div>
      <div class="update-actions"><button class="btn primary sm" id="updateNow">Update</button>
      <button class="link" id="updateSkip">Ignore</button></div>`;
    layer.append(notice);
    const apply = notice.querySelector('#updateNow'), skip = notice.querySelector('#updateSkip');
    let panel, check = {disabled:false}, status = {textContent:''};
    let ignored = '', latest = '', pending = '', previous = '', manual = false, timer;
    try { ignored = localStorage.getItem(key) || ''; } catch {}
    const place = () => {
      const open = panel?.classList.contains('open');
      const parent = open ? panel : layer;
      if (notice.parentNode !== parent) parent.insertBefore(notice, open ? panel.querySelector('.body') : null);
    };
    function queue(action) {
      pending = action;
      check.disabled = true;
      status.textContent = action === 'check' ? 'Checking GitHub…' : 'Downloading update…';
      clearTimeout(timer);
      timer = setTimeout(() => {
        pending = ''; previous = ''; manual = false;
        status.textContent = 'No response. Restart Izify and try again.';
        check.disabled = false;
        notice.hidden = true;
        toast('Update service unavailable');
      }, action === 'check' ? 135000 : 75000);
    }
    function attach(menu) {
      panel = menu;
      const button = panel.querySelector('#updateCheck'), label = panel.querySelector('#updateStatus');
      button.disabled = check.disabled;
      if (status.textContent) label.textContent = status.textContent;
      check = button;
      status = label;
      check.onclick = requestCheck;
    }
    function detach() {
      if (!panel) return;
      check.onclick = null;
      check = {disabled:check.disabled};
      status = {textContent:status.textContent};
      panel = null;
      place();
    }
    function requestCheck() {
      manual = true;
      previous = '';
      notice.hidden = true;
      queue('check');
    };
    skip.onclick = () => {
      ignored = latest;
      try { localStorage.setItem(key, latest); } catch { toast('Ignored for this session'); }
      notice.hidden = true;
      status.textContent = 'Ignored v' + latest;
      manual = false;
    };
    apply.onclick = event => {
      if (!event.isTrusted || apply.disabled || notice.hidden) return;
      save();
      apply.disabled = skip.disabled = true;
      apply.textContent = 'Updating…';
      queue('apply:' + latest);
    };
    function poll(state, next, mode) {
      if (pending) {
        const action = pending;
        pending = '';
        return action;
      }
      const signature = [state, next, mode].join('|');
      if (previous === signature) return '';
      previous = signature;
      latest = next;
      const busy = state === 'checking' || state === 'installing';
      if (!busy) clearTimeout(timer);
      check.disabled = busy;
      notice.hidden = true;
      const messages = {
        idle: 'Checking on startup…', checking: 'Checking GitHub…', current: 'You’re up to date.',
        installing: 'Installing v' + latest + '…', updated: 'Updated to v' + latest + '.',
        offline: 'Couldn’t check GitHub. Try again later.', failed: 'Update failed. Check again to retry.'
      };
      status.textContent = messages[state] || '';
      if (state === 'available' && /^\d+\.\d+\.\d+$/.test(latest)) {
        const hidden = ignored === latest && !manual;
        status.textContent = hidden ? 'Ignored v' + latest : 'Version ' + latest + ' available';
        notice.querySelector('strong').textContent = 'Izify ' + latest + ' is available';
        notice.querySelector('p').textContent = mode === 'installed'
          ? 'You’re on v' + version + '. Your settings will be kept.'
          : 'Source build. Pull the latest version in Git.';
        apply.hidden = mode !== 'installed';
        apply.textContent = 'Update';
        apply.disabled = skip.disabled = false;
        place();
        notice.hidden = hidden;
      } else if (state === 'installing') {
        notice.querySelector('strong').textContent = 'Updating Izify…';
        notice.querySelector('p').textContent = 'Keep Spotify open while the update installs.';
        apply.disabled = skip.disabled = true;
        place(); notice.hidden = false;
      } else if (state === 'failed') toast(messages.failed);
      else if (state === 'updated' && latest === version) toast(messages.updated);
      if (!busy && state !== 'idle') manual = false;
      return '';
    }
    window.__izifyUpdates = Object.freeze({poll, get pending() { return !!pending; }});
    return {place, attach, detach, destroy() { clearTimeout(timer); detach(); notice.remove(); delete window.__izifyUpdates; }};
  };
})();
