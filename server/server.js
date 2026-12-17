// Minimal SmartTracker API: GET/POST/DELETE /api/activities, persisted to a JSON file.
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { randomUUID } = require('node:crypto');

const DATA_FILE = process.env.DATA_FILE || path.join(__dirname, 'activities.json');
const load = () => (fs.existsSync(DATA_FILE) ? JSON.parse(fs.readFileSync(DATA_FILE, 'utf8')) : []);
const save = (list) => fs.writeFileSync(DATA_FILE, JSON.stringify(list, null, 2));

const send = (res, status, body) => {
  res.writeHead(status, { 'Content-Type': 'application/json' });
  res.end(body === undefined ? '' : JSON.stringify(body));
};

const readJson = (req) => new Promise((resolve, reject) => {
  let raw = '';
  req.on('data', (c) => { raw += c; if (raw.length > 1e6) req.destroy(); });
  req.on('end', () => { try { resolve(JSON.parse(raw || '{}')); } catch (e) { reject(e); } });
});

const validate = (a) => {
  const ok = Number.isFinite(a.latitude) && Math.abs(a.latitude) <= 90 &&
    Number.isFinite(a.longitude) && Math.abs(a.longitude) <= 180 &&
    typeof a.timestamp === 'string' && !Number.isNaN(Date.parse(a.timestamp));
  return ok ? null : 'latitude, longitude and an ISO timestamp are required';
};

const app = async (req, res) => {
  const { pathname } = new URL(req.url, 'http://x');
  const match = pathname.match(/^\/api\/activities(?:\/([\w-]+))?\/?$/);
  if (!match) return send(res, 404, { error: 'Not found' });
  const id = match[1];

  if (req.method === 'GET' && !id) {
    return send(res, 200, load().sort((a, b) => b.timestamp.localeCompare(a.timestamp)));
  }
  if (req.method === 'POST' && !id) {
    let body;
    try { body = await readJson(req); } catch { return send(res, 400, { error: 'Invalid JSON' }); }
    const error = validate(body);
    if (error) return send(res, 400, { error });
    const activity = {
      id: randomUUID(),
      latitude: body.latitude,
      longitude: body.longitude,
      imagePath: typeof body.imagePath === 'string' ? body.imagePath : '',
      timestamp: new Date(body.timestamp).toISOString(),
      remoteImageUrl: typeof body.remoteImageUrl === 'string' ? body.remoteImageUrl : null,
    };
    save([activity, ...load()]);
    return send(res, 201, activity);
  }
  if (req.method === 'DELETE' && id) {
    const list = load();
    const rest = list.filter((a) => a.id !== id);
    if (rest.length === list.length) return send(res, 404, { error: 'Not found' });
    save(rest);
    return send(res, 200, { deleted: id });
  }
  return send(res, 405, { error: 'Method not allowed' });
};

const server = http.createServer((req, res) => app(req, res).catch(() => send(res, 500, { error: 'Server error' })));
if (require.main === module) {
  const port = process.env.PORT || 3000;
  server.listen(port, () => console.log(`SmartTracker API on http://localhost:${port}/api`));
}
module.exports = server;
