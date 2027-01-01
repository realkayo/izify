/* Decode each built-in image once. CSS receives short URLs instead of repeated base64. */
(() => {
  const M=window.__izifyModules ||= {},urls=new Set();
  function decode(value) {
    const comma=value.indexOf(',');
    const encoded=value.slice(comma+1);
    let bytes;
    if (Uint8Array.fromBase64) bytes=Uint8Array.fromBase64(encoded);
    else {
      const decoded=atob(encoded);
      bytes=new Uint8Array(decoded.length);
      for(let i=0;i<bytes.length;i++)bytes[i]=decoded.charCodeAt(i);
    }
    return URL.createObjectURL(new Blob([bytes],{type:value.slice(5,value.indexOf(';'))}));
  }
  M.assetURL=name=>{
    const images=window.__izifyAssets.images,value=images?.[name];
    if(!value?.startsWith('data:'))return value||'';
    if(!/^data:[^;,]+;base64,/.test(value))return value;
    const url=decode(value);urls.add(url);images[name]=url;return url;
  };
  // Keep the original data URL in preferences. Never embed a multi-MB string
  // into the DOM/CSS, and release the previous URL only after the swap.
  M.createWallpaper = () => {
    let source='',url='';
    return {
      set(element,value,gradient) {
        let next=url;
        if(value!==source){
          next='';
          if(/^data:image\/(?:png|jpeg|webp|gif);base64,/i.test(value)){
            try { next=decode(value); } catch { /* Let the browser handle other encodings. */ }
          }
        }
        element.style.backgroundImage=value?'url('+JSON.stringify(next||value)+')':gradient;
        if(url && url!==next) URL.revokeObjectURL(url);
        source=value;url=next;
      },
      destroy(){if(url)URL.revokeObjectURL(url);source=url='';}
    };
  };
  M.releaseAssets=()=>{for(const url of urls)URL.revokeObjectURL(url);urls.clear();};
})();
