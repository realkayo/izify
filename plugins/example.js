/* @izify-plugin {"id":"example","name":"My first addon","description":"Addon template with logs and automatic cleanup.","author":"Your name","version":"1.0.0"} */
izify.registerPlugin({
  id: 'example',
  start(api) {
    api.log.info('Addon started.');
    api.style('[data-testid="now-playing-widget"] img { outline: 1px solid #ed52d3; }');
    api.on(document, 'visibilitychange', () => api.log.debug('Window visible:', !document.hidden));
    return () => api.log.info('Addon stopped.');
  },
});
