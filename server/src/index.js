import "dotenv/config";
import express from "express";
import cors from "cors";
import helmet from "helmet";
import rateLimit from "express-rate-limit";
import bcrypt from "bcryptjs";
import jwt from "jsonwebtoken";
import pg from "pg";
import { WebSocketServer } from "ws";
import { createServer } from "node:http";
import { z } from "zod";

const { Pool } = pg;
const app = express();
// Render runs behind a trusted reverse proxy; required for rate-limit client IP detection.
app.set("trust proxy", 1);
const server = createServer(app);
// Prefer Neon’s pooled hostname for Render-to-Neon connections. Keep the
// username, password, database and query parameters from the configured URL.
const databaseUrl = new URL(process.env.DATABASE_URL);
if (/^ep-[^.]+\\.c-/.test(databaseUrl.hostname) && !databaseUrl.hostname.includes("-pooler")) {
  databaseUrl.hostname = databaseUrl.hostname.replace(/^(ep-[^.]+)(\\.c-)/, "$1-pooler$2");
}
const pool = new Pool({
  connectionString: databaseUrl.toString(),
  ssl: process.env.NODE_ENV === "production" ? { rejectUnauthorized: false } : false,
  connectionTimeoutMillis: 15000,
  keepAlive: true
});
const JWT_SECRET = process.env.JWT_SECRET;
if (!JWT_SECRET || JWT_SECRET.length < 32) throw new Error("JWT_SECRET must be at least 32 characters");

app.use(helmet());
app.use(cors({ origin: process.env.WEB_ORIGIN?.split(",") ?? false }));
app.use(express.json({ limit: "32kb" }));
app.use("/api/auth", rateLimit({ windowMs: 15 * 60 * 1000, limit: 20, standardHeaders: true, legacyHeaders: false }));

const tokenFor = (user) => jwt.sign({ sub: user.id }, JWT_SECRET, { expiresIn: "7d", issuer: "cherrygram-api" });
async function auth(req, res, next) {
  try {
    const value = req.headers.authorization?.replace(/^Bearer\s+/i, "");
    if (!value) return res.status(401).json({ error: "Authentication required" });
    const payload = jwt.verify(value, JWT_SECRET, { issuer: "cherrygram-api" });
    const result = await pool.query("SELECT id, username, display_name, avatar_url, bio, show_last_seen, is_searchable, created_at FROM users WHERE id=$1", [payload.sub]);
    if (!result.rowCount) return res.status(401).json({ error: "Invalid session" });
    req.user = result.rows[0];
    next();
  } catch { res.status(401).json({ error: "Invalid or expired token" }); }
}

app.get("/api/health", (_req, res) => res.json({ ok: true, service: "Cherrygram API", version: "0.1.0" }));

app.post("/api/auth/register", async (req, res, next) => {
  try {
    const input = z.object({ username: z.string().min(3).max(24).regex(/^[a-zA-Z0-9_]+$/), password: z.string().min(10).max(72), displayName: z.string().min(1).max(48) }).parse(req.body);
    const hash = await bcrypt.hash(input.password, 12);
    const result = await pool.query("INSERT INTO users(username,password_hash,display_name) VALUES($1,$2,$3) RETURNING id,username,display_name,avatar_url,bio,show_last_seen,is_searchable,created_at", [input.username.toLowerCase(), hash, input.displayName]);
    res.status(201).json({ user: result.rows[0], token: tokenFor(result.rows[0]) });
  } catch (error) { if (error.code === "23505") return res.status(409).json({ error: "Username is already taken" }); next(error); }
});

app.post("/api/auth/login", async (req, res, next) => {
  try {
    const input = z.object({ username: z.string().min(3).max(24), password: z.string().min(1).max(72) }).parse(req.body);
    const result = await pool.query("SELECT id,username,display_name,password_hash,created_at FROM users WHERE username=$1", [input.username.toLowerCase()]);
    const user = result.rows[0];
    if (!user || !(await bcrypt.compare(input.password, user.password_hash))) return res.status(401).json({ error: "Incorrect username or password" });
    delete user.password_hash;
    res.json({ user, token: tokenFor(user) });
  } catch (error) { next(error); }
});

app.get("/api/me", auth, (req, res) => res.json({ user: req.user }));

app.patch("/api/me", auth, async (req, res, next) => {
  try {
    const input = z.object({
      displayName: z.string().trim().min(1).max(48).optional(),
      avatarUrl: z.string().url().max(500).nullable().optional(),
      bio: z.string().trim().max(160).nullable().optional(),
      showLastSeen: z.boolean().optional(),
      isSearchable: z.boolean().optional()
    }).refine(value => Object.keys(value).length > 0).parse(req.body);
    const result = await pool.query(
      "UPDATE users SET display_name=COALESCE($1,display_name), avatar_url=CASE WHEN $2::boolean THEN $3 ELSE avatar_url END, bio=CASE WHEN $4::boolean THEN $5 ELSE bio END, show_last_seen=COALESCE($6,show_last_seen), is_searchable=COALESCE($7,is_searchable) WHERE id=$8 RETURNING id,username,display_name,avatar_url,bio,show_last_seen,is_searchable,created_at",
      [input.displayName ?? null, Object.hasOwn(input, "avatarUrl"), input.avatarUrl ?? null, Object.hasOwn(input, "bio"), input.bio ?? null, input.showLastSeen ?? null, input.isSearchable ?? null, req.user.id]
    );
    res.json({ user: result.rows[0] });
  } catch (error) { next(error); }
});

app.get("/api/users/:username", auth, async (req, res, next) => {
  try {
    const result = await pool.query("SELECT id,username,display_name,avatar_url,created_at FROM users WHERE username=$1 AND is_searchable=TRUE", [req.params.username.toLowerCase()]);
    if (!result.rowCount) return res.status(404).json({ error: "User not found" });
    res.json({ user: result.rows[0] });
  } catch (error) { next(error); }
});

app.get("/api/users/search", auth, async (req, res, next) => {
  try {
    const q = String(req.query.q ?? "").trim().toLowerCase();
    if (q.length < 2) return res.json({ users: [] });
    const result = await pool.query("SELECT id,username,display_name FROM users WHERE username LIKE $1 AND id<>$2 AND is_searchable=TRUE ORDER BY username LIMIT 20", [`%${q}%`, req.user.id]);
    res.json({ users: result.rows });
  } catch (error) { next(error); }
});

app.post("/api/conversations", auth, async (req, res, next) => {
  const client = await pool.connect();
  try {
    const input = z.object({ memberIds: z.array(z.string().uuid()).min(1).max(49), title: z.string().max(100).optional() }).parse(req.body);
    const members = [...new Set([req.user.id, ...input.memberIds])];
    await client.query("BEGIN");
    const created = await client.query("INSERT INTO conversations(title,is_group) VALUES($1,$2) RETURNING id,title,is_group,created_at", [input.title ?? null, members.length > 2]);
    for (const memberId of members) await client.query("INSERT INTO conversation_members(conversation_id,user_id) VALUES($1,$2)", [created.rows[0].id, memberId]);
    await client.query("COMMIT");
    res.status(201).json({ conversation: created.rows[0] });
  } catch (error) { await client.query("ROLLBACK"); next(error); }
  finally { client.release(); }
});

app.get("/api/conversations", auth, async (req, res, next) => {
  try {
    const result = await pool.query(`
      SELECT c.id,c.title,c.created_at,
      COALESCE(json_agg(json_build_object('id',u.id,'username',u.username,'displayName',u.display_name)) FILTER (WHERE u.id IS NOT NULL),'[]') AS members
      FROM conversations c
      JOIN conversation_members mine ON mine.conversation_id=c.id AND mine.user_id=$1
      LEFT JOIN conversation_members cm ON cm.conversation_id=c.id
      LEFT JOIN users u ON u.id=cm.user_id
      GROUP BY c.id ORDER BY c.created_at DESC`, [req.user.id]);
    res.json({ conversations: result.rows });
  } catch (error) { next(error); }
});

app.get("/api/conversations/:id/messages", auth, async (req, res, next) => {
  try {
    const membership = await pool.query("SELECT 1 FROM conversation_members WHERE conversation_id=$1 AND user_id=$2", [req.params.id, req.user.id]);
    if (!membership.rowCount) return res.status(404).json({ error: "Conversation not found" });
    const result = await pool.query(`SELECT m.id,m.body,m.created_at,u.id AS sender_id,u.username,u.display_name
      FROM messages m JOIN users u ON u.id=m.sender_id
      WHERE m.conversation_id=$1 ORDER BY m.created_at DESC LIMIT 100`, [req.params.id]);
    res.json({ messages: result.rows.reverse() });
  } catch (error) { next(error); }
});

app.post("/api/conversations/:id/messages", auth, async (req, res, next) => {
  try {
    const { body } = z.object({ body: z.string().trim().min(1).max(4000) }).parse(req.body);
    const membership = await pool.query("SELECT 1 FROM conversation_members WHERE conversation_id=$1 AND user_id=$2", [req.params.id, req.user.id]);
    if (!membership.rowCount) return res.status(404).json({ error: "Conversation not found" });
    const result = await pool.query("INSERT INTO messages(conversation_id,sender_id,body) VALUES($1,$2,$3) RETURNING id,conversation_id,sender_id,body,created_at", [req.params.id, req.user.id, body]);
    const message = result.rows[0];
    broadcast(req.params.id, { type: "message:new", message });
    res.status(201).json({ message });
  } catch (error) { next(error); }
});

const wss = new WebSocketServer({ noServer: true });
const clients = new Map();
function broadcast(conversationId, payload) {
  for (const client of clients.get(String(conversationId)) ?? []) if (client.readyState === 1) client.send(JSON.stringify(payload));
}
server.on("upgrade", (request, socket, head) => {
  if (request.url !== "/ws") return socket.destroy();
  wss.handleUpgrade(request, socket, head, (ws) => wss.emit("connection", ws, request));
});
wss.on("connection", (ws) => {
  let userId = null;
  const joined = new Set();
  const timeout = setTimeout(() => { if (!userId) ws.close(4401, "Authenticate first"); }, 5000);
  ws.on("message", async (raw) => {
    try {
      const data = JSON.parse(raw.toString());
      if (!userId && data.type === "auth" && typeof data.token === "string") {
        const payload = jwt.verify(data.token, JWT_SECRET, { issuer: "cherrygram-api" });
        userId = payload.sub; clearTimeout(timeout); ws.send(JSON.stringify({ type: "auth:ok" })); return;
      }
      if (!userId) return ws.close(4401, "Authenticate first");
      if (data.type === "conversation:join") {
        const check = await pool.query("SELECT 1 FROM conversation_members WHERE conversation_id=$1 AND user_id=$2", [data.conversationId, userId]);
        if (!check.rowCount) return;
        const key = String(data.conversationId);
        if (!clients.has(key)) clients.set(key, new Set());
        clients.get(key).add(ws); joined.add(key);
        ws.send(JSON.stringify({ type: "conversation:joined", conversationId: key }));
      }
    } catch { ws.send(JSON.stringify({ type: "error", error: "Invalid event" })); }
  });
  ws.on("close", () => { clearTimeout(timeout); for (const key of joined) clients.get(key)?.delete(ws); });
});

app.use((error, _req, res, _next) => {
  if (error instanceof z.ZodError) return res.status(400).json({ error: "Invalid request", details: error.issues });
  console.error(error);
  res.status(500).json({ error: "Internal server error" });
});

const port = Number(process.env.PORT || 3000);
server.listen(port, () => console.log(`Cherrygram API listening on :${port}`));
