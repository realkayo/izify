/* Spotify keeps its own styles unless a particular control has been changed. */
(() => {
  'use strict';
  const M = window.__izifyModules;
  const surfaces = ['main','sidebar','rightbar','player','topbar'];
  const hasWallpaper = ({bg,decor}) => !!(bg.image || bg.gradient || bg.pattern !== 'none' ||
    (!M.isLightMode?.() && decor.wallpaper !== 'none'));

  // The marker, text and player controls do not need a CSSOM scan. Start the
  // selector observer only for edits that need Spotify's generated selectors.
  M.nativePlan = state => {
    const {colors,areas,bg,style} = state, base = M.themeDefaults;
    const keys = new Set(M.themeColorKeys.filter(k=>colors[k] !== base.colors[k]));
    const grid = hasWallpaper(state) || bg.panelOpacity !== 100 || bg.glass ||
      surfaces.some(k=>areas[k]) || ['surfaceRadius','gapSize','borders','shadows'].some(k=>style[k] !== base.style[k]);
    return {keys, mode: keys.size || grid ? 'scoped:' + [...keys].join(',') : ''};
  };

  M.buildNativeCSS = state => {
    const {colors:c,areas:a,bg:b,style:s} = state, S = M.themeSelectors, base = M.themeDefaults;
    const changed = key => s[key] !== base.style[key];
    const color = key => c[key] !== base.colors[key];
    const rules = [];
    function rule(selector, ...declarations) {
      const values = declarations.filter(Boolean);
      if (values.length) rules.push(`${selector}{${values.join('!important;')}!important}`);
    }

    // Only the changed palette keys are referenced by the selective color pass.
    const vars = [];
    for (const key of M.themeColorKeys) {
      if (!color(key)) continue;
      const rgb = [1,3,5].map(i=>parseInt(c[key].slice(i,i+2),16));
      vars.push('--izify-color-'+key+':'+c[key], '--izify-rgb-'+key+':'+rgb.join(','));
    }
    rule(':root',...vars);
    rule(':root,.encore-dark-theme,.encore-light-theme,.encore-base-set',
      color('text') && '--text-base:'+c.text, color('subtext') && '--text-subdued:'+c.subtext,
      color('accent') && '--essential-bright-accent:'+c.accent, color('accent') && '--text-bright-accent:'+c.accent);
    rule('.encore-bright-accent-set',color('button') && '--background-base:'+c.button,
      color('button') && '--text-base:'+M.themeOnColor(c.button));
    rule('html,body',color('bg') && 'background-color:'+c.bg, color('text') && 'color:'+c.text);
    rule('::selection',color('selection') && 'background-color:'+c.selection);
    rule('*',color('scrollbar') && 'scrollbar-color:'+c.scrollbar+' transparent');
    rule('[role="tooltip"]',color('tooltip') && 'background-color:'+c.tooltip);
    rule(`:is(${S.card}):hover,:is(${S.rows}):hover`, color('hover') && 'background-color:'+c.hover);
    rule(S.card, color('card') && 'background-color:'+c.card, changed('cardRound') && 'border-radius:'+s.cardRound+'px');

    if (hasWallpaper(state)) {
      rule('#main','position:relative','z-index:1');
      rule('.Root,#main,'+S.layout,'background:transparent');
    }
    for (const name of surfaces) {
      const fill = a[name] || c.panel;
      const paint = a[name] || color('panel') || b.panelOpacity !== 100;
      const panelColor = b.panelOpacity === 100 ? fill : `color-mix(in srgb,${fill} ${b.panelOpacity}%,transparent)`;
      rule(S[name],paint && 'background-color:'+panelColor,paint && '--background-base:'+panelColor,
        b.glass && `backdrop-filter:blur(${b.glass}px)`,changed('surfaceRadius') && 'border-radius:'+s.surfaceRadius+'px',
        s.borders && 'border:1px solid '+c.border,s.shadows && 'box-shadow:0 8px 28px '+c.shadow+'38');
    }
    for (const name of ['menus','search']) rule(S[name],a[name] && 'background-color:'+a[name]);
    rule(S.layout,changed('gapSize') && 'gap:'+s.gapSize+'px',changed('gapSize') && '--panel-gap:'+s.gapSize+'px');
    rule(S.rows,changed('rowHeight') && 'height:'+s.rowHeight+'px',changed('rowHeight') && 'min-height:'+s.rowHeight+'px');
    rule(S.covers,changed('coverRound') && 'border-radius:'+s.coverRound+'px');
    rule('[data-testid="play-button"],[data-testid="play-button"] .encore-bright-accent-set',
      changed('buttonRound') && 'border-radius:'+s.buttonRound+'px');
    rule('.main-entityHeader-backgroundColor,.main-actionBarBackground-background,[data-testid="entity-header"],[data-testid="playlist-header"]',
      !s.albumTint && 'background-image:none',!s.albumTint && 'background-color:'+c.panel);
    rule('html',changed('fontScale') && 'font-size:'+s.fontScale+'%');
    const font = s.font && JSON.stringify(s.font)+',sans-serif';
    rule(':root',font && '--encore-body-font-stack:'+font,font && '--encore-title-font-stack:'+font);
    rule('body,button,input,textarea,select,[class*="encore-text"],h1,h2,h3,p,a',
      font && 'font-family:'+font,s.letterSpacing && 'letter-spacing:'+s.letterSpacing+'px');
    rule('*,*::before,*::after',s.noAnim && 'transition:none',s.noAnim && 'animation:none');
    for (const name of ['progress','volume']) {
      const bar = `:is(${S[name]})`;
      const fill = a[name] || (color('accent') && c.accent);
      const height = changed('progressHeight') && s.progressHeight+'px';
      rule(`${bar},${bar} [data-testid="progress-bar"]`,height && '--progress-bar-height:'+height,
        fill && '--fg-color:'+fill,fill && '--is-active-fg-color:'+fill,fill && '--progress-bar-active-color:'+fill);
      rule(bar+' .x-progressBar-fillColor',fill && 'background-color:'+fill,height && 'height:'+height);
    }
    return [...rules,M.markerCSS(state)].filter(Boolean).join('\n');
  };
})();
