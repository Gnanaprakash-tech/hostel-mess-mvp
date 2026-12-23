// Secure server file: the browser talks ONLY to this server. This server talks to Neon.
// Neon's URLs, the access token and the session stay here, never in the browser.
const AUTH = (process.env.AUTH_URL || '').replace(/\/+$/, '');
const DATA = (process.env.DATA_API_URL || '').replace(/\/+$/, '');
const LOGIN_DOMAIN = process.env.LOGIN_DOMAIN || 'mess.local';
const COOKIE = 'mess_sess';
const TABLES = new Set((process.env.ALLOWED_TABLES ||
  'hostel,user_account,inout_log,attendance_report,weekly_menu,daily_menu,menu_change_log,meal_waste,meal_feedback,general_feedback,holiday_calendar,college_event,outing_schedule,weather_log,audit_log,v_meal_review_summary'
).split(',').map(s => s.trim()).filter(Boolean));

const baseHeaders = () => new Headers({ 'Content-Type': 'application/json', 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' });
const json = (obj, status = 200, cookies = []) => {
  const h = baseHeaders(); cookies.forEach(c => h.append('Set-Cookie', c));
  return new Response(JSON.stringify(obj), { status, headers: h });
};
const siteOrigin = req => process.env.SITE_URL || new URL(req.url).origin;

// ---- our own session cookie (HttpOnly: JavaScript in the browser cannot read it) ----
const pack = o => Buffer.from(JSON.stringify(o)).toString('base64url');
const unpack = s => { try { return JSON.parse(Buffer.from(s, 'base64url').toString()); } catch { return null; } };
const readCookie = (req, name) => {
  const p = (req.headers.get('cookie') || '').split(/;\s*/).find(x => x.startsWith(name + '='));
  return p ? p.slice(name.length + 1) : null;
};
const secure = req => (new URL(req.url).hostname === 'localhost' ? '' : '; Secure');
const sessionCookie = (req, o) => `${COOKIE}=${pack(o)}; HttpOnly; SameSite=Strict; Path=/; Max-Age=604800${secure(req)}`;
const clearCookie = req => `${COOKIE}=; HttpOnly; SameSite=Strict; Path=/; Max-Age=0${secure(req)}`;

// ---- Neon Auth session cookies (we keep only the session token, to keep the cookie small) ----
const mergeJar = (jar, res) => {
  for (const c of (res.headers.getSetCookie ? res.headers.getSetCookie() : [])) {
    const nv = c.split(';')[0], i = nv.indexOf('=');
    const k = nv.slice(0, i).trim(), v = nv.slice(i + 1);
    if (!k.includes('session_token')) continue;
    if (!v || /max-age=0/i.test(c)) delete jar[k]; else jar[k] = v;
  }
  return jar;
};
const jarString = jar => Object.entries(jar).map(([k, v]) => `${k}=${v}`).join('; ');
const authFetch = (req, path, { method = 'GET', body, cookie } = {}) => fetch(AUTH + path, {
  method, body, signal: AbortSignal.timeout(10000),
  headers: { Origin: siteOrigin(req), 'Content-Type': 'application/json', ...(cookie ? { Cookie: cookie } : {}) },
});
const claims = jwt => { try { return JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString()); } catch { return {}; } };

// Asks Neon Auth for a fresh access token (JWT, lives about 15 minutes).
async function refresh(req, jar) {
  const r = await authFetch(req, '/get-session', { cookie: jarString(jar) });
  mergeJar(jar, r);
  const jwt = r.headers.get('set-auth-jwt');
  if (r.status !== 200 || !jwt) return null;
  return { c: jar, j: jwt, e: claims(jwt).exp || 0 };
}

async function currentSession(req) {
  const raw = readCookie(req, COOKIE), s = raw && unpack(raw);
  if (!s || !s.c || !s.j) return null;
  if (s.e - Date.now() / 1000 > 60) return { s, cookie: null };
  const n = await refresh(req, s.c);
  return n ? { s: n, cookie: sessionCookie(req, n) } : null;
}

// ---- routes ----
async function login(req) {
  let b; try { b = await req.json(); } catch { return json({ message: 'Bad request.' }, 400); }
  const id = String(b.loginId || '').trim().toLowerCase(), pw = String(b.password || '');
  if (!id || !pw || id.length > 100 || pw.length > 200) return json({ message: 'Enter your login ID and password.' }, 400);
  const email = id.includes('@') ? id : `${id}@${LOGIN_DOMAIN}`;
  const r = await authFetch(req, '/sign-in/email', { method: 'POST', body: JSON.stringify({ email, password: pw }) });
  if (r.status !== 200) return json({ message: 'Wrong login ID or password.' }, 401);
  const n = await refresh(req, mergeJar({}, r));
  if (!n) return json({ message: 'Signed in, but no access token was returned.' }, 502);
  return json({ sub: claims(n.j).sub }, 200, [sessionCookie(req, n)]);
}

async function session(req) {
  const ses = await currentSession(req);
  if (!ses) return json({ message: 'Not signed in.' }, 401, [clearCookie(req)]);
  return json({ sub: claims(ses.s.j).sub }, 200, ses.cookie ? [ses.cookie] : []);
}

async function logout(req) {
  const raw = readCookie(req, COOKIE), s = raw && unpack(raw);
  if (s && s.c) { try { await authFetch(req, '/sign-out', { method: 'POST', body: '{}', cookie: jarString(s.c) }); } catch {} }
  return json({ ok: true }, 200, [clearCookie(req)]);
}

async function data(req, parts) {
  const table = parts[1];
  if (!table || !/^[a-z_]+$/.test(table) || !TABLES.has(table)) return json({ message: 'Not allowed.' }, 403);
  if (!['GET', 'POST', 'PATCH', 'DELETE'].includes(req.method)) return json({ message: 'Not allowed.' }, 405);
  const ses = await currentSession(req);
  if (!ses) return json({ message: 'Your session has ended. Please sign in again.' }, 401, [clearCookie(req)]);
  const body = req.method === 'GET' ? undefined : await req.text();
  if (body && body.length > 100000) return json({ message: 'Request too large.' }, 413);
  const headers = { Authorization: `Bearer ${ses.s.j}`, Accept: 'application/json' };
  if (body) headers['Content-Type'] = 'application/json';
  const prefer = req.headers.get('prefer');
  if (prefer && /^return=(minimal|representation)$/.test(prefer)) headers.Prefer = prefer;
  const r = await fetch(`${DATA}/${table}${new URL(req.url).search}`, { method: req.method, headers, body, signal: AbortSignal.timeout(15000) });
  const out = baseHeaders();
  out.set('Content-Type', r.headers.get('content-type') || 'application/json');
  if (ses.cookie) out.append('Set-Cookie', ses.cookie);
  return new Response(await r.text(), { status: r.status, headers: out });
}

async function health() {
  const t = async u => { try { return (await fetch(u, { signal: AbortSignal.timeout(6000) })).status; } catch { return 'unreachable'; } };
  return json({ auth: await t(AUTH + '/ok'), dataApi: await t(DATA + '/hostel?limit=1'),
    note: 'auth should be 200. dataApi 401 or 200 means reachable (401 is normal without a login).' });
}

export async function handle(req) {
  if (!AUTH || !DATA) return json({ message: 'Server is not configured: set AUTH_URL and DATA_API_URL.' }, 500);
  const parts = new URL(req.url).pathname.replace(/^\/api\/?/, '').split('/').filter(Boolean);
  const origin = req.headers.get('origin');
  if (req.method !== 'GET' && origin && origin !== siteOrigin(req)) return json({ message: 'Bad origin.' }, 403);
  try {
    if (parts[0] === 'login' && req.method === 'POST') return await login(req);
    if (parts[0] === 'logout' && req.method === 'POST') return await logout(req);
    if (parts[0] === 'session' && req.method === 'GET') return await session(req);
    if (parts[0] === 'data') return await data(req, parts);
    if (parts[0] === 'health' && req.method === 'GET') return await health();
    return json({ message: 'Not found.' }, 404);
  } catch {
    return json({ message: 'The server could not reach the database service. Try again.' }, 502);
  }
}
