const http = require("http");
const { WebSocketServer } = require("ws");
const { Pool } = require("pg");

const PORT = process.env.PORT || 8080;
const pool = new Pool({ connectionString: process.env.DATABASE_URL });

// Online clients by lowercase @username
const clients = new Map();

async function initDB() {
  await pool.query(`
    CREATE TABLE IF NOT EXISTS messages (
      id TEXT PRIMARY KEY,
      from_user TEXT NOT NULL,
      to_user TEXT NOT NULL,
      payload TEXT NOT NULL,
      created_at TIMESTAMPTZ DEFAULT NOW(),
      delivered BOOLEAN DEFAULT FALSE
    );
  `);
  console.log("PostgreSQL ready");
}

const server = http.createServer((req, res) => {
  if (req.url === "/health") {
    res.writeHead(200, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ status: "ok", online: clients.size }));
    return;
  }
  res.writeHead(404);
  res.end("Pulse Online Server v3.0");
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

    // 1. Auth / Register online session
    if (msg.type === "auth" && typeof msg.username === "string") {
      myUser = msg.username.trim().replace(/^@/, "").toLowerCase();
      if (!myUser) return;
      clients.set(myUser, ws);
      ws.send(JSON.stringify({ type: "auth_ok", username: myUser }));

      // Deliver any queued offline messages
      const pending = await pool.query(
        "SELECT id, from_user, payload FROM messages WHERE to_user = $1 AND delivered = FALSE ORDER BY created_at ASC",
        [myUser]
      );
      for (const row of pending.rows) {
        ws.send(JSON.stringify({ type: "msg", id: row.id, from: row.from_user, payload: row.payload }));
        await pool.query("UPDATE messages SET delivered = TRUE WHERE id = $1", [row.id]);
      }
      return;
    }

    // 2. Relay encrypted message to target @username
    if (msg.type === "msg" && myUser && typeof msg.to === "string" && typeof msg.payload === "string") {
      const target = msg.to.trim().replace(/^@/, "").toLowerCase();
      const id = msg.id || `${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
      const targetWs = clients.get(target);

      if (targetWs && targetWs.readyState === 1) {
        targetWs.send(JSON.stringify({ type: "msg", id, from: myUser, payload: msg.payload }));
        ws.send(JSON.stringify({ type: "ack", id, delivered: true }));
      } else {
        // Store offline in PostgreSQL until recipient comes online
        await pool.query(
          "INSERT INTO messages (id, from_user, to_user, payload, delivered) VALUES ($1, $2, $3, $4, FALSE) ON CONFLICT DO NOTHING",
          [id, myUser, target, msg.payload]
        );
        ws.send(JSON.stringify({ type: "ack", id, delivered: false }));
      }
    }
  });

  ws.on("close", () => {
    if (myUser && clients.get(myUser) === ws) {
      clients.delete(myUser);
    }
  });
});

initDB().then(() => {
  server.listen(PORT, () => console.log(`Pulse Online Server listening on :${PORT}`));
});
