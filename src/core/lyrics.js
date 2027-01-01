/* Character markers follow Spotify's active lyric state; no second playback clock. */
(() => {
  'use strict';
  const M=window.__izifyModules ||= {};
  M.lyricsMarkerCSS = state => {
    if (!M.lyricsMarker(state).url) return '';
    const gap = M.themeCharacter(state) === 'gaara' ? 60 : 52;
    return `
      [data-izify-lyrics-track][data-izify-marker]{position:relative!important}
      [data-izify-marker] > [data-testid="lyrics-line"]{padding-inline-start:${gap}px!important}
      .izify-lyrics-marker{position:absolute;top:0;inset-inline-start:4px;object-fit:contain;pointer-events:none;
        user-select:none;z-index:2;filter:drop-shadow(0 2px 6px #0005);transition:transform .38s cubic-bezier(.22,1,.36,1)}
      .izify-lyrics-marker[hidden]{display:none!important}.izify-lyrics-marker[data-moving="false"]{transition:none}
      @media(prefers-reduced-motion:reduce){.izify-lyrics-marker{transition:none!important}}`;
  };
  M.createLyricsDecoration=({getState=()=>window.izify?.state,setPreference=(p,v)=>window.izify?.set(p,v)}={})=>{
    const lineSelector='[data-testid="lyrics-line"]';
    let enabled=false,observer=null,timer=null,activeSelectors=[],dirty=true,character='';
    let art = {id:'none',url:''};
    let groups=null, sceneDirty=true;
    const panels=new Map();
    const scenes=new Map();
    function removeScene(scene){
      scene.tools.remove();scene.layer.remove();delete scene.frame.dataset.izifyLyricsFrame;delete scene.viewport.dataset.izifyLyricsViewport;
      for(const source of scene.sources)delete source.dataset.izifyLyricsScene;
    }
    function syncScenes(){
      // The artwork is a sibling of the scroll viewport, never part of its content.
      // CSS sizes it to the panel; scrolling needs no JS or background-position correction.
      const wanted=new Map();
      for(const source of document.querySelectorAll('[style*="--lyrics-color-background"]:not([data-testid="lyrics-npv-section"])')){
        let viewport=source;
        while(viewport&&viewport!==document.body&&!(viewport.scrollHeight>viewport.clientHeight&&/auto|scroll/.test(getComputedStyle(viewport).overflowY)))viewport=viewport.parentElement;
        if(!viewport||viewport===document.body||!viewport.parentElement)continue;
        if(!wanted.has(viewport))wanted.set(viewport,new Set());wanted.get(viewport).add(source);
      }
      for(const [viewport,scene] of scenes)if(!wanted.has(viewport)){removeScene(scene);scenes.delete(viewport);}
      for(const [viewport,sources] of wanted){
        let scene=scenes.get(viewport);
        if(!scene){
          const frame=viewport.parentElement,layer=document.createElement('div');layer.className='izify-lyrics-scene';layer.setAttribute('aria-hidden','true');
          frame.dataset.izifyLyricsFrame='';viewport.dataset.izifyLyricsViewport='';frame.prepend(layer);
          const tools=document.createElement('div');tools.className='izify-gaara-tools';
          const focus=document.createElement('button');focus.type='button';focus.className='izify-gaara-focus';focus.title='Highlight only the line being sung';
          focus.addEventListener('click',()=>setPreference('decor.gaaraFocus',!getState().decor.gaaraFocus));tools.append(focus);frame.append(tools);
          scene={frame,viewport,layer,tools,focus,sources:new Set()};scenes.set(viewport,scene);
        }
        const focused=getState()?.decor.gaaraFocus===true;scene.focus.setAttribute('aria-pressed',String(focused));
        const label=focused?'Exit focus':'Focus lyrics';if(scene.focus.textContent!==label)scene.focus.textContent=label;
        for(const source of scene.sources)if(!sources.has(source))delete source.dataset.izifyLyricsScene;
        for(const source of sources)source.dataset.izifyLyricsScene='';scene.sources=sources;
      }
    }
    function discover(){
      activeSelectors=[];
      const walk=rules=>{for(const rule of rules){
        if(rule.selectorText&&rule.cssText.includes('--lyrics-color-active')&&rule.style?.color==='var(--lyrics-color-active)'&&!rule.selectorText.includes(':hover')&&rule.style.pointerEvents!=='none')activeSelectors.push(rule.selectorText);
        else if(rule.cssRules)walk(rule.cssRules);
      }};
      for(const sheet of document.styleSheets){if(sheet.ownerNode?.id?.startsWith('izify-'))continue;try{walk(sheet.cssRules);}catch{}}
      dirty=false;
    }
    const current=line=>line.getAttribute('aria-current')==='true'||line.dataset.active==='true'||activeSelectors.some(selector=>{try{return line.matches(selector);}catch{return false;}});
    function remove(panel){
      panel.marker?.remove();panel.resize.disconnect();panel.observe.disconnect();delete panel.container.dataset.izifyLyricsTrack;
      delete panel.container.dataset.izifyMarker;
      for(const line of panel.lines)delete line.dataset.izifyLyricActive;
    }
    function collectTracks(){
      groups=new Map();
      for(const line of document.querySelectorAll(lineSelector)){
        // Unsynchronised lyrics have no active line: they keep the styling without a marker.
        const container=line.parentElement;if(!container)continue;
        if(!groups.has(container))groups.set(container,[]);groups.get(container).push(line);
      }
      for(const [container,panel] of panels)if(!groups.has(container)){remove(panel);panels.delete(container);}
    }
    function update(){
      timer=null;if(!enabled||document.hidden)return;
      if(!groups)collectTracks();
      if(dirty&&groups.size)discover();
      if(sceneDirty){
        sceneDirty=false;
        if(character==='gaara'&&!M.isLightMode?.())syncScenes();
        else if(scenes.size){for(const scene of scenes.values())removeScene(scene);scenes.clear();}
      }
      for(const [container,lines] of groups){
        let panel=panels.get(container);
        if(!panel){
          container.dataset.izifyLyricsTrack='';
          const resize=new ResizeObserver(()=>{panel.geometryDirty=true;sceneDirty=true;schedule();});resize.observe(container);
          const observe=new MutationObserver(records=>{if(records.some(record=>record.target.matches?.(lineSelector)))schedule();});
          observe.observe(container,{subtree:true,attributes:true,attributeFilter:['class','aria-current','data-active']});
          panel={container,marker:null,resize,observe,lines:[],active:null,geometryDirty:true};panels.set(container,panel);
        }
        if(panel.lines!==lines){
          const retained=new Set(lines);
          for(const line of panel.lines)if(!retained.has(line))delete line.dataset.izifyLyricActive;
          panel.lines=lines;panel.geometryDirty=true;
        }
        const active=lines.find(current);
        if (art.url && (active || panel.marker)) {
          if (!panel.marker?.isConnected) {
            const marker = document.createElement('img');
            marker.alt='';marker.setAttribute('aria-hidden','true');marker.draggable=false;marker.hidden=true;
            container.dataset.izifyMarker='';
            container.append(marker);
            panel.marker=marker;panel.geometryDirty=true;panel.size=0;
          }
          if (panel.marker.src !== art.url) {
            panel.marker.className='izify-lyrics-marker izify-lyrics-'+art.id;
            panel.marker.src=art.url;
          }
        } else if (panel.marker) {
          panel.marker.remove();panel.marker=null;delete container.dataset.izifyMarker;
        }
        if(panel.active===active&&!panel.geometryDirty)continue;
        panel.geometryDirty=false;
        if(panel.active!==active){if(panel.active)delete panel.active.dataset.izifyLyricActive;if(active)active.dataset.izifyLyricActive='';}
        if (!panel.marker) { panel.active=active;continue; }
        const rect=active?.getBoundingClientRect();
        if(!rect?.height){panel.marker.hidden=true;panel.active=null;continue;}
        const origin=container.getBoundingClientRect(),style=getComputedStyle(active);
        const size=Math.max(24,Math.min(42,parseFloat(style.fontSize)||32));
        if(panel.size!==size){panel.marker.style.width=size+'px';panel.marker.style.height=size+'px';panel.size=size;}
        const y=rect.top-origin.top+container.scrollTop+(Math.min(rect.height,parseFloat(style.lineHeight)||rect.height)-size)/2;
        // First appearance has no fly-in from the top; subsequent lines glide together.
        panel.marker.dataset.moving=panel.active?'true':'false';
        panel.marker.style.transform=`translate3d(0,${y}px,0)`;panel.marker.hidden=false;panel.active=active;
      }
    }
    function schedule(){if(enabled&&!document.hidden&&!timer)timer=setTimeout(update,80);}
    const sheet = n => n?.matches?.('style,link[rel="stylesheet"]') && !n.id.startsWith('izify-') && !n.dataset.izifyPlugin;
    function onSheetLoad(event){
      if(sheet(event.target)){dirty=true;schedule();}
    }
    function mutations(records){
      let changed=false;
      for(const r of records){
        const target=r.target.nodeType===3?r.target.parentElement:r.target;
        if(sheet(target)){dirty=changed=true;continue;}
        if(target?.matches?.(lineSelector))changed=true;
        for(const nodes of [r.addedNodes,r.removedNodes]){
          for(const n of nodes){
            if(n.nodeType!==1)continue;
            if(sheet(n)){dirty=changed=true;continue;}
            if(groups && (n.matches(lineSelector)||n.querySelector(lineSelector))){
              groups=null;sceneDirty=changed=true;
            }
          }
        }
      }
      if(changed)schedule();
    }
    function visibility(){
      clearTimeout(timer);timer=null;
      observer.disconnect();
      for(const panel of panels.values()){panel.observe.disconnect();panel.resize.disconnect();}
      if(document.hidden){groups=null;return;}
      observer.observe(document.body,{subtree:true,childList:true});
      observer.observe(document.head,{subtree:true,childList:true,characterData:true});
      for(const panel of panels.values()){
        panel.geometryDirty=true;
        panel.resize.observe(panel.container);
        panel.observe.observe(panel.container,{subtree:true,attributes:true,attributeFilter:['class','aria-current','data-active']});
      }
      groups=null;dirty=sceneDirty=true;
      update();
    }
    function stop(){
      enabled=false;clearTimeout(timer);timer=null;observer?.disconnect();observer=null;
      groups=null;activeSelectors=[];
      document.removeEventListener('visibilitychange',visibility);
      document.removeEventListener('load',onSheetLoad,true);
      for(const scene of scenes.values())removeScene(scene);scenes.clear();
      for(const panel of panels.values())remove(panel);panels.clear();
    }
    return {
      releaseDetached(){
        if(!document.hidden||!enabled)return;
        groups=null;
        for(const [container,panel] of panels){
          if(!container.isConnected){remove(panel);panels.delete(container);continue;}
          panel.lines=panel.lines.filter(line=>{
            if(line.parentElement===container)return true;
            delete line.dataset.izifyLyricActive;
            return false;
          });
          if(panel.active?.parentElement!==container)panel.active=null;
          if(!panel.marker?.isConnected)panel.marker=null;
        }
        for(const [viewport,scene] of scenes){
          if(!viewport.isConnected||viewport.parentElement!==scene.frame){removeScene(scene);scenes.delete(viewport);}
          else for(const source of scene.sources)if(!source.isConnected)scene.sources.delete(source);
        }
      },
      apply(state){
        const next=M.themeCharacter(state);
        art=M.lyricsMarker(state);
        sceneDirty=true;
        if(!next && !art.url){stop();character='';return;}
        if(next!==character){stop();character=next;}
        if(!enabled){
          enabled=true;dirty=true;
          document.addEventListener('visibilitychange',visibility);
          document.addEventListener('load',onSheetLoad,true);
          observer=new MutationObserver(mutations);
          visibility();
        }
        schedule();
      },
      destroy:stop,
    };
  };
})();
