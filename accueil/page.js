document.getElementById('langue').addEventListener('click', function () {
  var langue = document.documentElement.lang === 'fr' ? 'en' : 'fr';
  document.documentElement.lang = langue;
  try { localStorage.setItem('langue', langue); } catch (e) {}
});
