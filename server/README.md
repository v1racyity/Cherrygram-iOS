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
- `GET /api/me` — Bearer token required
- `GET /api/conversations` — Bearer token required
- `GET /api/conversations/:id/messages` — Bearer token required
- `POST /api/conversations/:id/messages` — `{ "body" }`, Bearer token required
- WebSocket `/ws`: send `{ "type":"auth", "token":"..." }`, then `{ "type":"conversation:join", "conversationId":"..." }`.

## Current MVP limits
Conversation creation, invitations, password reset, email/phone verification, file uploads, push notifications, message editing/deletion and end-to-end encryption are not implemented yet. Do not use this MVP for sensitive conversations. Deploy behind HTTPS and configure backups, monitoring and strict CORS before inviting users.
