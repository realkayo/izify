/* One marker description drives the picker, previews and native player. */
(() => {
  const M = window.__izifyModules;
  const shapes = {
    heart: 'M12 21 3 12C-3 5 6-2 12 5 18-2 27 5 21 12Z',
    star: 'M12 1 15 8 23 9 17 15 19 23 12 19 5 23 7 15 1 9 9 8Z',
    spark: 'M12 0C14 9 15 10 24 12 15 14 14 15 12 24 10 15 9 14 0 12 9 10 10 9 12 0Z'
  };
  const names = M.markerNames = {
    none:'Original', heart:'Heart', star:'Star', spark:'Spark',
    kuromi:'Kuromi', gaara:'Gaara seal', gourd:'Gourd', custom:'My image'
  };
  M.normalizeMarkers = d => {
    if (!Object.hasOwn(names,d.progressHandle)) d.progressHandle = 'none';
    if (d.volumeHandle !== 'match' && !Object.hasOwn(names,d.volumeHandle)) d.volumeHandle = 'match';
    if (d.lyricsMarker !== 'theme' && !Object.hasOwn(names,d.lyricsMarker)) d.lyricsMarker = 'theme';
    for (const key of ['markerImage','lyricsImage']) {
      if (typeof d[key] !== 'string' || d[key].length > 65536 ||
          !/^data:image\/png;base64,[A-Za-z0-9+/]+=*$/.test(d[key])) d[key] = '';
    }
    if (!d.lyricsImage && d.lyricsMarker === 'custom') d.lyricsMarker = 'none';
    if (!d.markerImage) {
      if (d.progressHandle === 'custom') d.progressHandle = 'none';
      if (d.volumeHandle === 'custom') d.volumeHandle = 'match';
    }
    d.markerSize = Math.max(12, Math.min(36, Math.round(Number(d.markerSize) || 26)));
  };
  function image(id, color, custom, lyrics=false) {
    if (id === 'custom') return custom;
    if (id === 'gourd') return M.assetURL('gaaraGourd');
    if (shapes[id]) {
      const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="${color}" d="${shapes[id]}"/></svg>`;
      return 'data:image/svg+xml,' + encodeURIComponent(svg);
    }
    if (lyrics) return M.characterAsset(id,'head');
    return M.characterAsset(id,'handle') || M.characterAsset(id,'head');
  }
  M.lyricsMarker = state => {
    const d = state.decor;
    const id = d.lyricsMarker === 'theme' ? M.themeCharacter(state) || 'none' : d.lyricsMarker;
    return {id,url:image(id,state.colors.accent,d.lyricsImage,true)};
  };
  function marker(state, volume) {
    const d = state.decor, color = state.areas[volume ? 'volume' : 'progress'] || state.colors.accent;
    const match = d.progressHandle === 'gaara' ? 'gourd' : d.progressHandle;
    const id = volume ? (d.volumeHandle === 'match' ? match : d.volumeHandle) : d.progressHandle;
    const url = image(id, color, d.markerImage);
    const size = url ? d.markerSize : 12;
    return {url, color, size};
  }
  M.markerCSS = state => ['progress','volume'].map(kind => {
    const {url,size} = marker(state,kind === 'volume');
    if (state.preset === 'spotify' && !url) return '';
    const selector = `:is(${M.themeSelectors[kind]}) [data-testid="progress-bar-handle"]`;
    const art = url ? `width:${size}px!important;height:${size}px!important;margin-left:-${size/2}px!important;
      margin-top:0!important;transform:translateY(-50%)!important;border-radius:0!important;
      background:transparent url(${JSON.stringify(url)}) center/contain no-repeat!important;box-shadow:none!important` : '';
    return `:is(${M.themeSelectors[kind]}) [data-testid="progress-bar"]{overflow:visible!important}
      ${selector}{display:flex!important;visibility:visible!important;opacity:1!important;${art}}`;
  }).join('\n');

  const lyricNames = {...names,none:'Off',gaara:'Gaara'};
  function picker(lyrics) {
    const title = lyrics ? 'Lyrics marker' : 'Time marker';
    const prefix = lyrics ? 'lyrics' : 'marker';
    const label = lyrics ? 'lyric-marker' : 'marker';
    return `<div class="section-title"><b>${title}</b><span id="${prefix}Name">${title}</span></div>
      <div class="marker-grid" role="group" aria-label="${title}">
        ${Object.entries(lyrics ? lyricNames : names).map(([id,name])=>
          `<button data-${label}="${id}" title="${name}" aria-label="${name}"><i></i></button>`).join('')}
      </div>
      <input id="${prefix}File" type="file" accept="image/png,image/webp,image/jpeg,image/gif" hidden>
      <div class="acts"><button class="link" id="${prefix}Upload">Upload image</button>
        <button class="link" id="${prefix}Clear" hidden>Remove image</button></div>`;
  }
  M.markerPanel = `<div class="section-title"><h2>Player</h2><button class="link" id="playerReset">Reset player</button></div>
    <div class="player-sample" aria-label="Player preview">
      <div class="player-line"><span>1:28</span><div class="sample-bar"><i></i></div><span>3:42</span></div>
      <div class="player-line volume-sample"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 9h4l6-5v16l-6-5H3zM16 8q4 4 0 8m3-11q7 7 0 14"/></svg><div class="sample-bar"><i></i></div></div>
    </div>
    ${picker(false)}${picker(true)}`;
  function bindPicker(panel, {change,toast}, lyrics) {
    const prefix = lyrics ? 'lyrics' : 'marker';
    const attr = lyrics ? 'lyricMarker' : 'marker';
    const buttons = [...panel.querySelectorAll(lyrics ? '[data-lyric-marker]' : '[data-marker]')];
    const file = panel.querySelector('#'+prefix+'File'), remove = panel.querySelector('#'+prefix+'Clear');
    const key = lyrics ? 'decor.lyricsMarker' : 'decor.progressHandle';
    const dataKey = lyrics ? 'decor.lyricsImage' : 'decor.markerImage';
    buttons.forEach(button => button.onclick = () => {
      const id = button.dataset[attr];
      if (id === 'custom' && remove.hidden) file.click();
      else change({[key]:id});
    });
    remove.onclick = () => change({[dataKey]:''});
    panel.querySelector('#'+prefix+'Upload').onclick = () => file.click();
    file.onchange = async () => {
      const input = file.files[0]; file.value = '';
      if (!input) return;
      if (input.size > 8*1024*1024 || !/^image\/(png|webp|jpeg|gif)$/.test(input.type)) {
        return toast('Choose a PNG, JPEG, WebP or GIF up to 8 MB');
      }
      let bitmap;
      try {
        bitmap = await createImageBitmap(input);
        if (!panel.isConnected) return;
        const canvas = document.createElement('canvas');
        canvas.width = canvas.height = 96;
        const scale = 96 / Math.max(bitmap.width,bitmap.height);
        const w = bitmap.width * scale, h = bitmap.height * scale;
        canvas.getContext('2d').drawImage(bitmap,(96-w)/2,(96-h)/2,w,h);
        change({[dataKey]:canvas.toDataURL('image/png'),[key]:'custom'});
      } catch { toast('Could not read that image'); }
      finally { bitmap?.close(); }
    };
    let lastArt, lastColor, lastId;
    return (id,color,custom) => {
      if (id === lastId && lastArt === custom && lastColor === color) return;
      lastArt = custom; lastColor = color; lastId = id;
      remove.hidden = !custom;
      panel.querySelector('#'+prefix+'Name').textContent = (lyrics ? lyricNames : names)[id];
      buttons.forEach(button => {
        const name = button.dataset[attr], art = image(name,color,custom,lyrics);
        button.setAttribute('aria-pressed',String(name === id));
        const icon = button.firstElementChild;
        icon.style.backgroundImage = art ? 'url("' + art + '")' : '';
        icon.textContent = art ? '' : name === 'none' ? (lyrics ? '⊘' : '●') : '+';
      });
    };
  }
  M.createMarkerPicker = (panel, options) => {
    const time = bindPicker(panel,options,false), lyrics = bindPicker(panel,options,true);
    const samples = [...panel.querySelectorAll('.sample-bar')];
    const volumeCustom = panel.querySelector('[data-path="decor.volumeHandle"] option[value="custom"]');
    const sizeInput = panel.querySelector('[data-path="decor.markerSize"]');
    let last = [];
    return state => {
      const d = state.decor;
      const inputs = [d.progressHandle,d.volumeHandle,d.markerImage,d.markerSize,state.style.progressHeight,
        state.areas.progress,state.areas.volume,state.colors.accent,d.lyricsImage,d.lyricsMarker,state.preset];
      if (inputs.every((v,i)=>last[i] === v)) return;
      last = inputs;
      const progress = marker(state,false), volume = marker(state,true);
      sizeInput.disabled = !progress.url && !volume.url;
      sizeInput.closest('.row').title = sizeInput.disabled ? 'Pick a custom marker to change its size' : '';
      volumeCustom.disabled = !d.markerImage;
      time(d.progressHandle,progress.color,d.markerImage);
      lyrics(M.lyricsMarker(state).id,state.colors.accent,d.lyricsImage);
      samples.forEach((bar,i) => {
        const {url,size,color} = i ? volume : progress;
        bar.style.setProperty('--bar',color);
        bar.style.height = state.style.progressHeight + 'px';
        const handle = bar.firstElementChild;
        handle.style.width = handle.style.height = size + 'px';
        handle.style.background = url ? 'center/contain no-repeat url("' + url + '")' : 'white';
        handle.style.borderRadius = url ? '0' : '50%';
      });
    };
  };
})();
