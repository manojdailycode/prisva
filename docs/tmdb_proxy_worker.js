/**
 * Prisva Edge TMDB Proxy (Cloudflare Worker)
 * Deploy on your own free Cloudflare Workers account if your mobile ISP
 * throttles or blocks direct connections to api.themoviedb.org / image.tmdb.org.
 *
 * Zero-Leak Design:
 * - Strips client IP identifying headers (`cf-connecting-ip`, `x-forwarded-for`, `x-real-ip`)
 * - Restricts proxied paths strictly to TMDB v3/v4 API & TMDB CDN images
 * - Returns strict CORS & security headers without caching user API keys in worker KV
 */
const ALLOWED_TMDB_API_PREFIX = "/3/";
const ALLOWED_IMAGE_PREFIX = "/t/p/";
const ALLOWED_JIKAN_PREFIX = "/jikan/";

export default {
  async fetch(request) {
    const url = new URL(request.url);

    if (request.method === "OPTIONS") {
      return new Response(null, {
        status: 204,
        headers: {
          "Access-Control-Allow-Origin": "*",
          "Access-Control-Allow-Methods": "GET, OPTIONS",
          "Access-Control-Allow-Headers": "Authorization, Content-Type",
          "Max-Age": "86400",
        },
      });
    }

    if (request.method !== "GET") {
      return new Response(JSON.stringify({ error: "Method not allowed" }), {
        status: 405,
        headers: { "Content-Type": "application/json" },
      });
    }

    let upstreamOrigin = null;
    let upstreamPath = url.pathname;
    if (url.pathname.startsWith(ALLOWED_TMDB_API_PREFIX)) {
      upstreamOrigin = "https://api.themoviedb.org";
    } else if (url.pathname.startsWith(ALLOWED_IMAGE_PREFIX)) {
      upstreamOrigin = "https://image.tmdb.org";
    } else if (url.pathname.startsWith(ALLOWED_JIKAN_PREFIX)) {
      upstreamOrigin = "https://api.jikan.moe";
      upstreamPath = url.pathname.slice("/jikan".length) || "/v4";
    } else {
      return new Response(JSON.stringify({ error: "Invalid proxy route" }), {
        status: 403,
        headers: { "Content-Type": "application/json" },
      });
    }

    const upstreamUrl = new URL(upstreamPath + url.search, upstreamOrigin);
    const headers = new Headers(request.headers);
    headers.delete("cf-connecting-ip");
    headers.delete("x-forwarded-for");
    headers.delete("x-real-ip");
    headers.delete("cookie");
    headers.set("Accept", "application/json");
    headers.set("User-Agent", "Prisva-Proxy/1.0");

    const response = await fetch(upstreamUrl.toString(), {
      method: "GET",
      headers,
    });

    const outHeaders = new Headers(response.headers);
    outHeaders.set("Access-Control-Allow-Origin", "*");
    outHeaders.set("X-Content-Type-Options", "nosniff");
    outHeaders.delete("set-cookie");

    return new Response(response.body, {
      status: response.status,
      headers: outHeaders,
    });
  },
};
