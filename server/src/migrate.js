import "dotenv/config";
import pg from "pg";
import { readFile } from "node:fs/promises";
const { Pool } = pg;
if (!process.env.DATABASE_URL) throw new Error("DATABASE_URL is required");
const databaseUrl = new URL(process.env.DATABASE_URL);
if (/^ep-[^.]+\.c-/.test(databaseUrl.hostname) && !databaseUrl.hostname.includes("-pooler")) {
  databaseUrl.hostname = databaseUrl.hostname.replace(/^(ep-[^.]+)(\.c-)/, "$1-pooler$2");
}
const pool = new Pool({
  connectionString: databaseUrl.toString(),
  ssl: process.env.NODE_ENV === "production" ? { rejectUnauthorized: false } : false,
  connectionTimeoutMillis: 15000,
  keepAlive: true
});
try {
  const schema = await readFile(new URL("../db/schema.sql", import.meta.url), "utf8");
  await pool.query(schema);
  console.log("Cherrygram database schema is ready.");
} finally { await pool.end(); }
