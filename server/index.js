const http = require("http");
const crypto = require("crypto");
const nodemailer = require("nodemailer");
const { WebSocketServer } = require("ws");
const { Pool } = require("pg");

const PORT = process.env.PORT || 8080;
const JWT_SECRET = process.env.JWT_SECRET || crypto.randomBytes(32).toString("hex");
const pool = new Pool({ connectionString: process.env.DATABASE_URL });
const clients = new Map();
const emailCodes = new Map(); // email -> { code, expiresAt }
const codeRateLimit = new Map(); // email -> lastSentMs
const loginRateLimit = new Map(); // ip -> { count, resetAt }

const mailer = process.env.SMTP_USER && process.env.SMTP_PASS
  ? nodemailer.createTransport({
      host: process.env.SMTP_HOST || "smtp.yandex.ru",
      port: Number(process.env.SMTP_PORT || 465),
      secure: true,
      auth: { user: process.env.SMTP_USER, pass: process.env.SMTP_PASS }
    })
  : null;

// --- Crypto Helpers (scrypt password hashing + HMAC-SHA256 JWT) ---
function hashPassword(password) {
  const salt = crypto.randomBytes(16).toString("hex");
  const derived = crypto.scryptSync(password, salt, 64).toString("hex");
  return `${salt}:${derived}`;
}

function verifyPassword(password, stored) {
  const [salt, key] = (stored || "").split(":");
  if (!salt || !key) return false;
  const derived = crypto.scryptSync(password, salt, 64);
  return crypto.timingSafeEqual(Buffer.from(key, "hex"), derived);
}

function signToken(payload) {
  const header = Buffer.from(JSON.stringify({ alg: "HS256", typ: "JWT" })).toString("base64url");
  const body = Buffer.from(JSON.stringify({ ...payload, iat: Date.now() })).toString("base64url");
  const sig = crypto.createHmac("sha256", JWT_SECRET).update(`${header}.${body}`).digest("base64url");
  return `${header}.${body}.${sig}`;
}

function verifyToken(token) {
  try {
    const [header, body, sig] = (token || "").split(".");
    if (!header || !body || !sig) return null;
    const expected = crypto.createHmac("sha256", JWT_SECRET).update(`${header}.${body}`).digest("base64url");
    if (sig !== expected) return null;
    return JSON.parse(Buffer.from(body, "base64url").toString("utf8"));
  } catch {
    return null;
  }
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    let data = "";
    req.on("data", (chunk) => {
      data += chunk;
      if (data.length > 15 * 1024 * 1024) reject(new Error("Payload too large"));
    });
    req.on("end", () => {
      try {
        resolve(data ? JSON.parse(data) : {});
      } catch (e) {
        reject(e);
      }
    });
  });
}

function sendJson(res, status, obj) {
  res.writeHead(status, { "Content-Type": "application/json" });
  res.end(JSON.stringify(obj));
}

async function initDB() {
  await pool.query(`
    CREATE TABLE IF NOT EXISTS users (
      id TEXT PRIMARY KEY,
      email TEXT UNIQUE NOT NULL,
      username TEXT UNIQUE NOT NULL,
      password_hash TEXT NOT NULL,
      public_key TEXT DEFAULT '',
      display_name TEXT DEFAULT '',
      bio TEXT DEFAULT '',
      avatar TEXT DEFAULT '⚡️',
      verified BOOLEAN DEFAULT FALSE,
      last_seen BIGINT DEFAULT 0,
      avatar_photo TEXT DEFAULT '',
      created_at TIMESTAMPTZ DEFAULT NOW()
    );
    ALTER TABLE users ADD COLUMN IF NOT EXISTS last_seen BIGINT DEFAULT 0;
    ALTER TABLE users ADD COLUMN IF NOT EXISTS avatar_photo TEXT DEFAULT '';
    CREATE TABLE IF NOT EXISTS user_aliases (
      alias TEXT PRIMARY KEY,
      owner_username TEXT NOT NULL
    );
    INSERT INTO user_aliases (alias, owner_username) VALUES
      ('pulse', 'pulse_creator'),
      ('creator', 'pulse_creator'),
      ('admin', 'pulse_creator'),
      ('support', 'pulse_creator'),
      ('official', 'pulse_creator'),
      ('dev', 'pulse_creator'),
      ('owner', 'pulse_creator')
    ON CONFLICT (alias) DO NOTHING;
    CREATE TABLE IF NOT EXISTS backups (
      user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
      encrypted_blob TEXT NOT NULL,
      updated_at TIMESTAMPTZ DEFAULT NOW()
    );
    CREATE TABLE IF NOT EXISTS messages (
      id TEXT PRIMARY KEY,
      from_user TEXT NOT NULL,
      to_user TEXT NOT NULL,
      payload TEXT NOT NULL,
      created_at TIMESTAMPTZ DEFAULT NOW(),
      delivered BOOLEAN DEFAULT FALSE
    );
  `);
  console.log("PostgreSQL v3.1 ready");
}

const server = http.createServer(async (req, res) => {
  try {
    const url = new URL(req.url, `http://${req.headers.host}`);

    if (req.method === "GET" && url.pathname === "/health") {
      return sendJson(res, 200, { status: "ok", version: "3.1.1", smtp: !!mailer, online: clients.size });
    }

    // POST /api/send-code (Yandex / Gmail SMTP 6-digit verification code + 60s rate limit)
    if (req.method === "POST" && url.pathname === "/api/send-code") {
      if (!mailer) return sendJson(res, 503, { error: "SMTP не настроен на сервере" });
      const body = await readJsonBody(req);
      const email = String(body.email || "").trim().toLowerCase();
      if (!email.includes("@")) return sendJson(res, 400, { error: "Некорректный email" });
      const existingEmail = await pool.query("SELECT id FROM users WHERE email = $1", [email]);
      if (existingEmail.rows.length > 0) {
        return sendJson(res, 409, { error: "Этот email уже зарегистрирован. Войдите в аккаунт." });
      }
      const lastSent = codeRateLimit.get(email) || 0;
      if (Date.now() - lastSent < 60_000) {
        return sendJson(res, 429, { error: "Подождите 60 секунд перед повторной отправкой кода" });
      }
      codeRateLimit.set(email, Date.now());
      const code = String(Math.floor(100000 + Math.random() * 900000));
      emailCodes.set(email, { code, expiresAt: Date.now() + 10 * 60 * 1000 });
      await mailer.sendMail({
        from: `"Pulse Messenger" <${process.env.SMTP_USER}>`,
        to: email,
        subject: `Код подтверждения Pulse: ${code}`,
        text: `Ваш код подтверждения для Pulse Messenger: ${code}\nКод действителен 10 минут.`
      });
      return sendJson(res, 200, { ok: true });
    }

    // POST /api/register
    if (req.method === "POST" && url.pathname === "/api/register") {
      const body = await readJsonBody(req);
      const email = String(body.email || "").trim().toLowerCase();
      const password = String(body.password || "");
      const code = String(body.code || "").trim();
      const username = String(body.username || "").trim().replace(/^@/, "").toLowerCase();
      const displayName = String(body.display_name || username).trim();
      const publicKey = String(body.public_key || "");

      if (!email.includes("@") || password.length < 6) {
        return sendJson(res, 400, { error: "Введите корректный email и пароль (минимум 6 символов)" });
      }
      if (mailer) {
        const saved = emailCodes.get(email);
        if (!saved || saved.code !== code || saved.expiresAt < Date.now()) {
          return sendJson(res, 400, { error: "Неверный или просроченный 6-значный код с почты" });
        }
        emailCodes.delete(email);
      }
      if (!/^[a-z0-9_]{4,24}$/.test(username)) {
        return sendJson(res, 400, { error: "Недопустимый @юзернейм (4–24 символа: a-z, 0-9, _)" });
      }
      const aliasCheck = await pool.query("SELECT owner_username FROM user_aliases WHERE alias = $1", [username]);
      if (aliasCheck.rows.length > 0) {
        return sendJson(res, 409, { error: "Этот @юзернейм уже занят" });
      }

      const id = crypto.randomUUID();
      const hash = hashPassword(password);
      const verified = username === "pulse_creator";

      try {
        await pool.query(
          "INSERT INTO users (id, email, username, password_hash, public_key, display_name, verified) VALUES ($1,$2,$3,$4,$5,$6,$7)",
          [id, email, username, hash, publicKey, displayName, verified]
        );
      } catch {
        return sendJson(res, 409, { error: "Email или @юзернейм уже занят" });
      }

      const token = signToken({ id, username, email });
      return sendJson(res, 200, {
        token,
        user: { id, email, username, display_name: displayName, bio: "", avatar: "⚡️", verified }
      });
    }

    // POST /api/login (with IP rate limit: 5 attempts per 5 minutes)
    if (req.method === "POST" && url.pathname === "/api/login") {
      const ip = (req.headers["x-forwarded-for"] || req.socket.remoteAddress || "unknown").toString();
      const rl = loginRateLimit.get(ip) || { count: 0, resetAt: Date.now() + 5 * 60_000 };
      if (Date.now() > rl.resetAt) { rl.count = 0; rl.resetAt = Date.now() + 5 * 60_000; }
      if (rl.count >= 5) {
        return sendJson(res, 429, { error: "Слишком много попыток входа. Подождите 5 минут." });
      }
      rl.count += 1;
      loginRateLimit.set(ip, rl);

      const body = await readJsonBody(req);
      const email = String(body.email || "").trim().toLowerCase();
      const password = String(body.password || "");
      const q = await pool.query("SELECT * FROM users WHERE email = $1", [email]);
      if (q.rows.length === 0 || !verifyPassword(password, q.rows[0].password_hash)) {
        return sendJson(res, 401, { error: "Неверный email или пароль" });
      }
      const u = q.rows[0];
      if (body.public_key) {
        await pool.query("UPDATE users SET public_key = $1 WHERE id = $2", [String(body.public_key), u.id]);
      }
      const token = signToken({ id: u.id, username: u.username, email: u.email });
      return sendJson(res, 200, {
        token,
        user: { id: u.id, email: u.email, username: u.username, display_name: u.display_name, bio: u.bio, avatar: u.avatar, verified: u.verified }
      });
    }

    // GET /api/users/search?q=... (global search across registered VPS users)
    if (req.method === "GET" && url.pathname === "/api/users/search") {
      const qStr = (url.searchParams.get("q") || "").trim().replace(/^@/, "").toLowerCase();
      if (!qStr) return sendJson(res, 200, []);
      const q = await pool.query(
        `SELECT DISTINCT u.username, u.display_name, u.bio, u.avatar, u.avatar_photo, u.verified, u.last_seen, u.public_key,
          COALESCE((SELECT array_agg(a.alias ORDER BY a.alias) FROM user_aliases a WHERE a.owner_username = u.username), ARRAY[]::TEXT[]) AS extra_usernames
         FROM users u
         LEFT JOIN user_aliases a ON a.owner_username = u.username
         WHERE u.username LIKE $1 OR lower(u.display_name) LIKE $1 OR a.alias LIKE $1
         ORDER BY u.verified DESC, u.username ASC LIMIT 20`,
        [`%${qStr}%`]
      );
      const rows = q.rows.map((u) => ({
        ...u,
        is_online: clients.has(u.username),
        last_seen: Number(u.last_seen || 0)
      }));
      return sendJson(res, 200, rows);
    }

    // GET /api/user/:username (supports main username OR any alias in user_aliases + returns extra_usernames & avatar_photo)
    if (req.method === "GET" && url.pathname.startsWith("/api/user/")) {
      const uname = url.pathname.replace("/api/user/", "").trim().toLowerCase();
      const aliasRow = await pool.query("SELECT owner_username FROM user_aliases WHERE alias = $1", [uname]);
      const targetUser = aliasRow.rows.length > 0 ? aliasRow.rows[0].owner_username : uname;
      const q = await pool.query(
        `SELECT u.username, u.display_name, u.bio, u.avatar, u.avatar_photo, u.verified, u.public_key, u.last_seen,
          COALESCE((SELECT array_agg(a.alias ORDER BY a.alias) FROM user_aliases a WHERE a.owner_username = u.username), ARRAY[]::TEXT[]) AS extra_usernames
         FROM users u WHERE u.username = $1`,
        [targetUser]
      );
      if (q.rows.length === 0) return sendJson(res, 404, { error: "Not found" });
      const u = q.rows[0];
      return sendJson(res, 200, {
        ...u,
        is_online: clients.has(u.username),
        last_seen: Number(u.last_seen || 0)
      });
    }

    // Authenticated endpoints
    const authHeader = req.headers.authorization || "";
    const session = verifyToken(authHeader.replace(/^Bearer\s+/i, ""));

    if (req.method === "PUT" && url.pathname === "/api/profile") {
      if (!session) return sendJson(res, 401, { error: "Unauthorized" });
      const body = await readJsonBody(req);
      const newUsername = body.username ? String(body.username).trim().replace(/^@/, "").toLowerCase() : null;
      const avatarPhoto = typeof body.avatar_photo === "string" ? body.avatar_photo : null;
      try {
        if (newUsername && /^[a-z0-9_]{4,24}$/.test(newUsername)) {
          const aliasOwner = await pool.query("SELECT owner_username FROM user_aliases WHERE alias = $1", [newUsername]);
          if (aliasOwner.rows.length > 0 && aliasOwner.rows[0].owner_username !== session.username) {
            return sendJson(res, 409, { error: "Этот @юзернейм уже занят" });
          }
          await pool.query(
            "UPDATE users SET username = $1, display_name = $2, bio = $3, avatar = $4, avatar_photo = COALESCE($5, avatar_photo) WHERE id = $6",
            [newUsername, String(body.display_name || ""), String(body.bio || ""), String(body.avatar || "⚡️"), avatarPhoto, session.id]
          );
          const newToken = signToken({ id: session.id, username: newUsername, email: session.email });
          return sendJson(res, 200, { ok: true, token: newToken, username: newUsername });
        } else {
          await pool.query(
            "UPDATE users SET display_name = $1, bio = $2, avatar = $3, avatar_photo = COALESCE($4, avatar_photo) WHERE id = $5",
            [String(body.display_name || ""), String(body.bio || ""), String(body.avatar || "⚡️"), avatarPhoto, session.id]
          );
          return sendJson(res, 200, { ok: true });
        }
      } catch {
        return sendJson(res, 409, { error: "Этот @юзернейм уже занят" });
      }
    }

    if (req.method === "PUT" && url.pathname === "/api/backup") {
      if (!session) return sendJson(res, 401, { error: "Unauthorized" });
      const body = await readJsonBody(req);
      if (typeof body.encrypted_blob !== "string") return sendJson(res, 400, { error: "Missing blob" });
      await pool.query(
        "INSERT INTO backups (user_id, encrypted_blob, updated_at) VALUES ($1, $2, NOW()) ON CONFLICT (user_id) DO UPDATE SET encrypted_blob = $2, updated_at = NOW()",
        [session.id, body.encrypted_blob]
      );
      return sendJson(res, 200, { ok: true });
    }

    if (req.method === "GET" && url.pathname === "/api/backup") {
      if (!session) return sendJson(res, 401, { error: "Unauthorized" });
      const q = await pool.query("SELECT encrypted_blob, updated_at FROM backups WHERE user_id = $1", [session.id]);
      if (q.rows.length === 0) return sendJson(res, 404, { error: "No backup found" });
      return sendJson(res, 200, q.rows[0]);
    }

    // POST /api/messages/send (reliable HTTP fallback — never drops a message!)
    if (req.method === "POST" && url.pathname === "/api/messages/send") {
      if (!session || !session.username) return sendJson(res, 401, { error: "Unauthorized" });
      const body = await readJsonBody(req);
      const fromUser = session.username.toLowerCase();
      const target = String(body.to || "").trim().replace(/^@/, "").toLowerCase();
      const payload = String(body.payload || "");
      const id = String(body.id || `${Date.now()}_${Math.random().toString(36).slice(2, 8)}`);
      if (!target || !payload) return sendJson(res, 400, { error: "Missing to or payload" });

      // Resolve alias if someone wrote to an alias
      const aliasRow = await pool.query("SELECT owner_username FROM user_aliases WHERE alias = $1", [target]);
      const realTarget = aliasRow.rows.length > 0 ? aliasRow.rows[0].owner_username : target;

      const targetWs = clients.get(realTarget);
      if (targetWs && targetWs.readyState === 1) {
        targetWs.send(JSON.stringify({ type: "msg", id, from: fromUser, payload }));
        return sendJson(res, 200, { ok: true, id, delivered: true });
      } else {
        const targetHash = crypto.createHmac("sha256", JWT_SECRET).update(realTarget).digest("hex").slice(0, 24);
        const key = crypto.createHash("sha256").update(JWT_SECRET).digest();
        const iv = crypto.randomBytes(12);
        const cipher = crypto.createCipheriv("aes-256-gcm", key, iv);
        const enc = Buffer.concat([cipher.update(fromUser, "utf8"), cipher.final()]);
        const encSender = `ENC:${iv.toString("base64")}.${enc.toString("base64")}.${cipher.getAuthTag().toString("base64")}`;
        await pool.query(
          "INSERT INTO messages (id, from_user, to_user, payload, delivered) VALUES ($1, $2, $3, $4, FALSE) ON CONFLICT DO NOTHING",
          [id, encSender, targetHash, payload]
        );
        return sendJson(res, 200, { ok: true, id, delivered: false });
      }
    }

    // GET /api/messages/pending (reliable HTTP pull on foreground / reconnect)
    if (req.method === "GET" && url.pathname === "/api/messages/pending") {
      if (!session || !session.username) return sendJson(res, 401, { error: "Unauthorized" });
      const myUser = session.username.toLowerCase();
      const myHash = crypto.createHmac("sha256", JWT_SECRET).update(myUser).digest("hex").slice(0, 24);
      const pending = await pool.query(
        "SELECT id, from_user, payload FROM messages WHERE (to_user = $1 OR to_user = $2) ORDER BY created_at ASC",
        [myHash, myUser]
      );
      const out = [];
      for (const row of pending.rows) {
        let sender = row.from_user;
        if (sender.startsWith("ENC:")) {
          try {
            const parts = sender.slice(4).split(".");
            const key = crypto.createHash("sha256").update(JWT_SECRET).digest();
            const decipher = crypto.createDecipheriv("aes-256-gcm", key, Buffer.from(parts[0], "base64"));
            decipher.setAuthTag(Buffer.from(parts[2], "base64"));
            sender = Buffer.concat([decipher.update(Buffer.from(parts[1], "base64")), decipher.final()]).toString("utf8");
          } catch {}
        }
        out.push({ id: row.id, from: sender, payload: row.payload });
        await pool.query("DELETE FROM messages WHERE id = $1", [row.id]);
      }
      return sendJson(res, 200, out);
    }

    // DELETE /api/messages/:peer (wipe any queued messages for this chat from VPS DB)
    if (req.method === "DELETE" && url.pathname.startsWith("/api/messages/")) {
      if (!session) return sendJson(res, 401, { error: "Unauthorized" });
      const peer = url.pathname.replace("/api/messages/", "").trim().replace(/^@/, "").toLowerCase();
      const myHash = crypto.createHmac("sha256", JWT_SECRET).update(session.username.toLowerCase()).digest("hex").slice(0, 24);
      const peerHash = crypto.createHmac("sha256", JWT_SECRET).update(peer).digest("hex").slice(0, 24);
      await pool.query(
        "DELETE FROM messages WHERE (to_user = $1 AND from_user = $2) OR (to_user = $2 AND from_user = $1) OR (to_user = $3 AND from_user = $4) OR (to_user = $4 AND from_user = $3)",
        [myHash, peerHash, session.username.toLowerCase(), peer]
      );
      return sendJson(res, 200, { ok: true });
    }

    sendJson(res, 404, { error: "Not found" });
  } catch (err) {
    console.error("API Error:", err);
    sendJson(res, 500, { error: err.message || "Server error" });
  }
});

const wss = new WebSocketServer({ server, path: "/ws" });

wss.on("connection", (ws) => {
  let myUser = null;

  ws.on("message", async (raw) => {
    let msg;
    try {
      msg = JSON.parse(raw.toString());
    } catch {
      return;
    }

    if (msg.type === "auth") {
      const session = verifyToken(String(msg.token || ""));
      if (!session || !session.username) {
        ws.send(JSON.stringify({ type: "auth_error", error: "Invalid or missing JWT token" }));
        ws.close();
        return;
      }
      myUser = session.username.toLowerCase();
      clients.set(myUser, ws);
      ws.send(JSON.stringify({ type: "auth_ok", username: myUser }));

      const myHash = crypto.createHmac("sha256", JWT_SECRET).update(myUser).digest("hex").slice(0, 24);
      const pending = await pool.query(
        "SELECT id, from_user, payload FROM messages WHERE (to_user = $1 OR to_user = $2) ORDER BY created_at ASC",
        [myHash, myUser]
      );
      for (const row of pending.rows) {
        let sender = row.from_user;
        if (sender.startsWith("ENC:")) {
          try {
            const parts = sender.slice(4).split(".");
            const key = crypto.createHash("sha256").update(JWT_SECRET).digest();
            const decipher = crypto.createDecipheriv("aes-256-gcm", key, Buffer.from(parts[0], "base64"));
            decipher.setAuthTag(Buffer.from(parts[2], "base64"));
            sender = Buffer.concat([decipher.update(Buffer.from(parts[1], "base64")), decipher.final()]).toString("utf8");
          } catch {}
        }
        ws.send(JSON.stringify({ type: "msg", id: row.id, from: sender, payload: row.payload }));
        // Zero-trace: immediately delete from PostgreSQL once delivered!
        await pool.query("DELETE FROM messages WHERE id = $1", [row.id]);
      }
      return;
    }

    if (msg.type === "msg" && myUser && typeof msg.to === "string" && typeof msg.payload === "string") {
      const target = msg.to.trim().replace(/^@/, "").toLowerCase();
      const id = msg.id || `${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
      const targetWs = clients.get(target);

      if (targetWs && targetWs.readyState === 1) {
        targetWs.send(JSON.stringify({ type: "msg", id, from: myUser, payload: msg.payload }));
        ws.send(JSON.stringify({ type: "ack", id, delivered: true }));
      } else {
        // Zero-trace offline queue: hash recipient & encrypt sender name
        const targetHash = crypto.createHmac("sha256", JWT_SECRET).update(target).digest("hex").slice(0, 24);
        const key = crypto.createHash("sha256").update(JWT_SECRET).digest();
        const iv = crypto.randomBytes(12);
        const cipher = crypto.createCipheriv("aes-256-gcm", key, iv);
        const enc = Buffer.concat([cipher.update(myUser, "utf8"), cipher.final()]);
        const encSender = `ENC:${iv.toString("base64")}.${enc.toString("base64")}.${cipher.getAuthTag().toString("base64")}`;
        await pool.query(
          "INSERT INTO messages (id, from_user, to_user, payload, delivered) VALUES ($1, $2, $3, $4, FALSE) ON CONFLICT DO NOTHING",
          [id, encSender, targetHash, msg.payload]
        );
        ws.send(JSON.stringify({ type: "ack", id, delivered: false }));
      }
    }
  });

  ws.on("close", () => {
    if (myUser && clients.get(myUser) === ws) {
      clients.delete(myUser);
      pool.query("UPDATE users SET last_seen = $1 WHERE username = $2", [Date.now(), myUser]).catch(() => {});
    }
  });
});

initDB().then(() => {
  server.listen(PORT, () => console.log(`Pulse Online Server v3.1 listening on :${PORT}`));
});
