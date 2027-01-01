/* Public personalization API and lifecycle. Palette generation stays in themes.js. */
(() => {
  'use strict';
  const M=window.__izifyModules ||= {};
  const clone=value=>JSON.parse(JSON.stringify(value));
  const controlProperties=['bg','text','hover','active','accent','ink'];
  M.createPersonalization = ({getState,selectPreset,setPreference,reset,getButton,defaultIcon,onError}) => {
    let engine=null,engineMode='',closed=false;
    const lyrics=M.createLyricsDecoration({getState,setPreference}),gaaraHome=M.createGaaraHome({getState,setPreference});
    const listeners=new Set();
    const writable=fn=>(...args)=>{if(closed)throw new Error('This personalization API was closed. Get the current Izify API.');return fn(...args);};
    function style(id,text) {
      let node = document.getElementById(id);
      if (!text) { node?.remove(); return; }
      if (!node) { node=document.createElement('style');node.id=id;document.head.append(node); }
      if (node.textContent !== text) node.textContent = text;
    }
    function syncButton(state=getState()){
      const button=getButton();if(!button)return;
      const native=state.preset==='spotify',c=state.colors;
      const values={bg:c.card,text:c.text,hover:c.hover,active:c.accent,accent:c.accent,ink:M.themeOnColor(c.accent)};
      for(const key of controlProperties){const property='--izify-control-'+key;native?button.style.removeProperty(property):button.style.setProperty(property,values[key]);}
      const image=M.characterAsset(state.decor.icon,'icon')||M.characterAsset(state.decor.icon,'head');
      const identity=image?state.decor.icon:'palette';
      if(button.dataset.izifyIcon!==identity){
        if(image){const icon=document.createElement('img');icon.src=image;icon.alt='';icon.setAttribute('aria-hidden','true');button.replaceChildren(icon);}
        else button.innerHTML=defaultIcon();
        button.dataset.izifyIcon=identity;
      }
    }
    function renderStyles(visual) {
      const native = visual.preset === 'spotify';
      style('izify-theme',native ? '' : M.buildThemeCSS(visual));
      style('izify-overrides',native ? M.buildNativeCSS(visual) : '');
      style('izify-lyric-marker',M.lyricsMarkerCSS(visual));
      style('izify-custom',!native || visual.nativeCss === true ? visual.css : '');
    }
    function apply(state){
      if(closed)return;
      const character=M.themeCharacter(state);
      if(character)document.documentElement.dataset.izifyCharacter=character;else delete document.documentElement.dataset.izifyCharacter;
      gaaraHome.apply(state);
      lyrics.apply(state);
      const visual=M.performanceTheme(state), native=state.preset==='spotify';
      const {mode,keys} = native ? M.nativePlan(visual) : {mode:'theme',keys:null};
      if (engineMode !== mode) {
        engine?.destroy();
        engine = mode ? M.createThemeEngine({keys,onSelectorsChanged:()=>{
          if (!closed) renderStyles(M.performanceTheme(getState()));
        }}) : null;
        engineMode = mode;
      }
      engine?.apply(visual);
      renderStyles(visual);
      if(native) document.documentElement.style.removeProperty('--izify-accent');
      else document.documentElement.style.setProperty('--izify-accent',state.colors.accent);
      syncButton(state);
      for(const listener of listeners){try{listener(clone(state));}catch(error){onError?.(error);}}
    }
    const status=()=>({native:engineMode!=='theme',...(engine?.status()||{adaptedRules:0,inaccessibleSheets:0,sheets:0,surfaces:{}})});
    const api=Object.freeze({
      getState:()=>clone(getState()),
      listPresets:()=>Object.entries(M.themePresets).map(([id,preset])=>({id,name:preset.name,description:preset.description,special:preset.decor.icon!=='none'})),
      applyPreset:writable(id=>selectPreset(id)),
      set:writable((path,value)=>setPreference(path,value)),
      reset:writable(()=>reset()),
      getStatus:status,
      getAsset:name=>M.assetURL(name)||null,
      subscribe:writable(fn=>{if(typeof fn!=='function')throw new TypeError('Pass a function to follow theme changes.');listeners.add(fn);return()=>listeners.delete(fn);}),
    });
    return {api,apply,syncButton,status,releaseDetached(){
      lyrics.releaseDetached();
      gaaraHome.releaseDetached();
    },destroy(){
      closed=true;listeners.clear();gaaraHome.destroy();lyrics.destroy();engine?.destroy();engine=null;
      delete document.documentElement.dataset.izifyCharacter;
      for(const id of ['izify-theme','izify-overrides','izify-lyric-marker','izify-custom'])style(id,'');
    }};
  };
})();
