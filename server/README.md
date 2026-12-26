# Cherrygram API

Independent backend for the Cherrygram messenger. This service does not use Telegram.

## Stack
- Node.js 20+, Express, PostgreSQL
- JWT sessions and bcrypt password hashing
- WebSocket events for live chat delivery

## Run locally
1. Create a PostgreSQL database.
2. Run `psql "$DATABASE_URL" -f db/schema.sql`.
3. Copy `.env.example` to `.env` and set a random `JWT_SECRET` (32+ characters), database URL and allowed web origin.
4. Run `npm install` and `npm start`.

## API
- `GET /api/health`
- `POST /api/auth/register` — `{ "username", "password", "displayName" }`
- `POST /api/auth/login` — `{ "username", "password" }`
- `GET /api/me` — Bearer token required\n- `PATCH /api/me` — update `displayName` and/or `avatarUrl`\n- `GET /api/users/:username` — public profile, Bearer token required\n- `GET /api/users/search?q=...` — search users, Bearer token required\n- `POST /api/conversations` — create a chat with `{ "memberIds": ["user-uuid"] }`
- `GET /api/conversations` — Bearer token required
- `GET /api/conversations/:id/messages` — Bearer token required
- `POST /api/conversations/:id/messages` — `{ "body" }`, Bearer token required
- WebSocket `/ws`: send `{ "type":"auth", "token":"..." }`, then `{ "type":"conversation:join", "conversationId":"..." }`.

## Current MVP limits
Conversation creation, invitations, password reset, email/phone verification, file uploads, push notifications, message editing/deletion and end-to-end encryption are not implemented yet. Do not use this MVP for sensitive conversations. Deploy behind HTTPS and configure backups, monitoring and strict CORS before inviting users.
\n## Web client connection\nIn the web preview, open the gear icon and enter the deployed API base URL (without a trailing slash). Then use “Войти / создать аккаунт”. The browser stores the session token locally. Configure `WEB_ORIGIN` to the exact deployed web origin before production use.\n