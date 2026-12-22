{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  config: { hostElement: document.getElementById('jeu') },
  onEntrypointLoaded: async (engine) => {
    const app = await engine.initializeEngine({ hostElement: document.getElementById('jeu') });
    document.getElementById('attente')?.remove();
    await app.runApp();
    // Après le lancement : la copie hors ligne ne ralentit pas le premier affichage.
    if ('serviceWorker' in navigator) setTimeout(async () => {
      try {
        await navigator.serviceWorker.register('sw.js');
        const reg = await navigator.serviceWorker.ready;
        reg.update().catch(() => {}); // Cherche une version neuve tout de suite, sans attendre que le navigateur y pense.
        // Le moteur d'affichage choisi par ce navigateur a été chargé avant la copie : on la complète.
        const moteur = performance.getEntriesByType('resource').map((r) => new URL(r.name)).filter((u) => u.origin === location.origin && u.pathname.startsWith('/canvaskit/')).map((u) => u.pathname);
        reg.active.postMessage({ garde: [...new Set(moteur)] });
      } catch (_) {}
    }, 8000);
  },
});
