// Shared helpers for the Midzi affiliate and admin pages.
window.MZ = (() => {
  const cfg = window.MIDZI_SUPABASE || {};
  const ready = !!(cfg.url && cfg.key && window.supabase);
  const sb = ready ? window.supabase.createClient(cfg.url, cfg.key, {auth: {persistSession: true, autoRefreshToken: true, detectSessionInUrl: true}}) : null;
  const $ = id => document.getElementById(id);
  const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'}[c]));
  const ced = n => 'GH₵ ' + Number(n || 0).toLocaleString('en-GH', {minimumFractionDigits: 0, maximumFractionDigits: 2});
  const day = d => d ? new Date(d).toLocaleDateString('en-GB', {day: 'numeric', month: 'short', year: 'numeric'}) : '';
  const SITE = (location.origin && location.origin.startsWith('http')) ? location.origin : 'https://midzisupplies.com';
  const PRODUCTS = [
    {id: 'emergency-kit', name: 'Portable tyre inflator and jump starter', price: 890, img: 'kit-case'},
    {id: 'jump-starter', name: 'Portable jump starter', price: 589, img: 'jump-starter'},
    {id: 'fire-blanket', name: 'Fire blanket', price: 99, img: 'fire-blanket'},
    {id: 'corner-guards', name: 'Clear corner guards, pack of 10', price: 20, img: 'guards-3'},
    {id: 'car-headrest', name: 'Car headrest', price: 89, img: 'car-headrest'},
    {id: 'lumbar-support', name: 'Car lumbar support', price: 109, img: 'lumbar-support'},
    {id: 'seat-pillows', name: 'Car lumbar support and headrest', price: 133, img: 'pillows'},
    {id: 'door-sill-protector', name: 'Door sill protector bar', price: 38, img: 'tape'}
  ];
  const src = n => /[\/.]/.test(n) ? n : 'img/cut/' + n + '.webp';
  // Live product list from the product manager, falling back to the list above.
  const loadProducts = async () => {
    if (!sb) return PRODUCTS;
    try {
      const {data, error} = await sb.from('products').select('id,name,price,images,active,sort').eq('active', true).order('sort').order('name');
      if (error || !data || !data.length) return PRODUCTS;
      return data.map(r => ({id: r.id, name: r.name, price: Number(r.price), img: (r.images || [])[0] || ''}));
    } catch (e) { return PRODUCTS; }
  };
  const link = (code, pid) => SITE + '/?ref=' + encodeURIComponent(code) + (pid ? '#p-' + pid : '');
  const toast = msg => {
    let t = $('toast');
    if (!t) { t = document.createElement('div'); t.id = 'toast'; t.setAttribute('role', 'status'); document.body.appendChild(t); }
    t.textContent = msg; t.classList.add('on'); clearTimeout(t._h); t._h = setTimeout(() => t.classList.remove('on'), 2200);
  };
  const copy = async text => {
    try { await navigator.clipboard.writeText(text); }
    catch (e) { const a = document.createElement('textarea'); a.value = text; document.body.appendChild(a); a.select(); try { document.execCommand('copy'); } catch (_) {} a.remove(); }
    toast('Copied');
  };
  const err = e => (e && (e.message || e.error_description)) || 'Something went wrong. Please try again.';
  return {sb, ready, $, esc, ced, day, SITE, PRODUCTS, loadProducts, src, link, copy, toast, err};
})();
