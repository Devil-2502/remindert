// Supabase Edge Function "ai-breakdown": chia một việc thành các bước nhỏ.
//
// Khóa Claude chỉ nằm ở đây (biến bí mật ANTHROPIC_API_KEY của Supabase),
// không bao giờ nằm trong ứng dụng. Supabase tự kiểm tra mã đăng nhập (JWT)
// trước khi chạy hàm, nên chỉ người đã đăng nhập vào ứng dụng mới gọi được.
//
// Triển khai:  supabase secrets set ANTHROPIC_API_KEY=...
//              supabase functions deploy ai-breakdown
import Anthropic from "npm:@anthropic-ai/sdk";

const client = new Anthropic({ apiKey: Deno.env.get("ANTHROPIC_API_KEY") });

const schema = {
  type: "object",
  properties: {
    subtasks: {
      type: "array",
      items: {
        type: "object",
        properties: {
          title: { type: "string" },
          minutes: { type: "integer" },
        },
        required: ["title", "minutes"],
        additionalProperties: false,
      },
    },
  },
  required: ["subtasks"],
  additionalProperties: false,
};

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
};

function reply(status: number, body: unknown) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "POST only" });

  let input: { title?: unknown; notes?: unknown };
  try {
    input = await req.json();
  } catch {
    return reply(400, { error: "Bad JSON" });
  }
  const title = typeof input.title === "string" ? input.title.trim().slice(0, 300) : "";
  const notes = typeof input.notes === "string" ? input.notes.trim().slice(0, 2000) : "";
  if (!title) return reply(400, { error: "Thiếu tên việc" });

  try {
    const response = await client.beta.messages.create({
      model: "claude-opus-5-5",
      max_tokens: 4000,
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      output_config: { format: { type: "json_schema", schema } },
      system:
        "Bạn giúp người dùng một ứng dụng nhắc việc chia một việc thành 3 đến 8 bước nhỏ, " +
        "cụ thể, làm được ngay. Viết tiếng Việt, mỗi bước bắt đầu bằng động từ, tối đa 80 ký tự, " +
        "không dùng emoji. minutes là ước lượng phút cho bước đó (1 đến 240).",
      messages: [
        {
          role: "user",
          content: notes ? `Việc: ${title}\nGhi chú: ${notes}` : `Việc: ${title}`,
        },
      ],
    });

    if (response.stop_reason === "refusal") {
      return reply(422, { error: "Không chia nhỏ được việc này." });
    }
    const text = response.content.find((b) => b.type === "text");
    if (!text || text.type !== "text") return reply(502, { error: "Không có kết quả" });
    const parsed = JSON.parse(text.text) as { subtasks: { title: string; minutes: number }[] };
    const subtasks = parsed.subtasks
      .map((s) => ({
        title: String(s.title).trim().slice(0, 120),
        minutes: Math.min(240, Math.max(1, Math.round(Number(s.minutes) || 5))),
      }))
      .filter((s) => s.title.length > 0)
      .slice(0, 8);
    return reply(200, { subtasks });
  } catch (e) {
    if (e instanceof Anthropic.APIError) {
      console.error("anthropic error", e.status, e.message);
      return reply(e.status === 429 ? 429 : 502, { error: "Dịch vụ AI đang bận, thử lại sau." });
    }
    console.error(e);
    return reply(500, { error: "Lỗi máy chủ" });
  }
});
