async function bankFetch(url, options = {}) {
    const headers = new Headers(options.headers || {});
    headers.set('X-Bank-Request', '1');
    const response = await fetch(url, {...options, headers, credentials: 'same-origin'});
    if (response.status === 401 && !url.endsWith('/giris')) location.replace('index.html');
    return response;
}
function escapeHtml(value) {
    return String(value ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
}
async function logout() {
    try { const res = await bankFetch('/api/Auth/cikis', {method:'POST'}); if (!res.ok && res.status !== 401) throw Error('Logout failed'); location.replace('index.html'); }
    catch { alert('Oturum kapatilamadi. Tekrar deneyin.'); }
}
