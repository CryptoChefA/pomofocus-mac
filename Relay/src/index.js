// Pomofocus relay: passes study-group and crew messages between Macs in the same room.
//
// Each room is one Durable Object. A message from one Mac goes to every other Mac in the
// room, then it's gone: nothing is stored or logged. The messages are sealed on the Macs
// with a key made from the group code, so the relay can't read them, and the room name is
// a hash that doesn't give the code away.

import { DurableObject } from "cloudflare:workers";

const MAX_PEOPLE = 8;
const MAX_BYTES = 8 * 1024;

export class Room extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    // Crews keep their line open with "ping"; Cloudflare answers "pong" itself, so the
    // room isn't woken for it.
    this.ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  async fetch(request) {
    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    const full = this.ctx.getWebSockets().length >= MAX_PEOPLE;
    this.ctx.acceptWebSocket(server);
    if (full) {
      server.send("full");
      server.close(4001, "full");
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(ws, message) {
    // Sealed messages are binary; anything else isn't from Pomofocus.
    if (typeof message === "string" || message.byteLength > MAX_BYTES) return;
    for (const other of this.ctx.getWebSockets()) {
      if (other === ws) continue;
      try {
        other.send(message);
      } catch {}
    }
  }

  async webSocketClose(ws, code) {
    try {
      ws.close(code === 1005 ? 1000 : code, "bye");
    } catch {}
  }

  async webSocketError(ws) {
    try {
      ws.close(1011, "error");
    } catch {}
  }
}

export default {
  async fetch(request, env) {
    const match = new URL(request.url).pathname.match(/^\/v1\/room\/([0-9a-f]{64})$/);
    if (!match) return new Response("Pomofocus relay\n", { status: 404 });
    if (request.headers.get("Upgrade") !== "websocket") {
      return new Response("Expected a WebSocket\n", { status: 426 });
    }
    return env.ROOMS.get(env.ROOMS.idFromName(match[1])).fetch(request);
  },
};
