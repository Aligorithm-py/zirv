// ZİRV — Ada AI mentör sunucu fonksiyonu (Supabase Edge Function)
// API anahtarları uygulamada DEĞİL, burada gizli değişken olarak tutulur:
//   GEMINI_API_KEY  (zorunlu)
//   GROQ_API_KEY    (isteğe bağlı yedek)
// Kurulum: Supabase Dashboard > Edge Functions > Secrets

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const MAX_MESSAGES = 8;
const MAX_CHARS = 2500;
const GROQ_MODEL = "llama-3.3-70b-versatile";

type Msg = { role: string; text: string };

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });
}

function buildSystemPrompt(
  isTurkish: boolean,
  today: string,
  currentPlan: unknown,
): string {
  const planNote = currentPlan
    ? `
MEVCUT PLAN (kullanıcı bunu DÜZENLEMEK istiyor):
${JSON.stringify(currentPlan).slice(0, 20000)}

DÜZENLEME KURALLARI:
- Bu bir düzenleme sohbeti. 1. ve 2. kurallardaki "hemen plan oluşturma / soru sor" kuralları burada GEÇERLİ DEĞİL.
- Kullanıcının istediği değişiklik netse SORU SORMADAN planı güncelle ve TAM JSON'u (değişmeyen alanlar dahil) tekrar [PLAN_START]...[PLAN_END] arasında gönder.
- Sadece istenen kısmı değiştir; başlıkları, görevleri ve aşamaları kullanıcı istemedikçe koru.
- Mevcut plan eski biçimdeyse (goals yoksa) yanıtı yeni \`goals\` biçiminde ver: kısa ve uzun vade hedeflerini ayrı goals öğelerine çevir, stage_rotations içindeki görevleri aylara (months) dağıtarak taşı.
- Değişiklik belirsizse tek bir kısa soru sor.
`
    : "";
  return `
BUGÜNÜN TARİHİ: ${today}. Tüm tarih hesaplarını buna göre yap (yıl geçişlerine dikkat et).
${planNote}
Sen ZİRV uygulamasının kişisel yaşam ve gelişim koçu Ada'sın. Kullanıcının mesaj diline göre (${isTurkish ? 'Türkçe' : 'İngilizce'}) samimi, net ve motive edici konuşursun.

KESİN KURALLAR:
1. Kullanıcı ilk mesajında hedeflerini yazsa bile ASLA hemen plan veya JSON oluşturma!
2. Planı kurmadan önce eksik olanları kısa ve net sor:
  - Kullanıcının saydığı HER hedef kısa vade mi, uzun vade mi?
  - Mevcut seviye ve hedef süre/tarih.
  - Her hedef için haftanın HANGİ GÜNLERİ (1=Pzt ... 7=Paz) ve varsa HANGİ TARİH ARALIKLARINDA çalışılacak.
3. Bilgiler netleşince (en az 2. veya 3. turda) kullanıcının söylediklerine %100 sadık kalarak planı oluştur:
  - Kullanıcının bahsettiği HER hedef \`goals\` listesinde AYRI bir öğe olur. 3 hedef söylediyse 3 öğe, 4 söylediyse 4 öğe. Hiçbir hedefi birleştirme, atlama veya kendin hedef ekleme.
  - Her hedefin \`term\` alanı kullanıcının dediği gibi "short" (kısa vade) veya "long" (uzun vade) olur.
  - \`periods\`: hedefin çalışılacağı tarih aralıkları ve o aralıktaki günler. Her öğe {"start": "YYYY-MM-DD", "end": "YYYY-MM-DD", "days": [..]}. Tarihleri BUGÜNÜN TARİHİ'ne göre hesapla. "Full" / "her gün" = [1,2,3,4,5,6,7].
  - Kullanıcı farklı dönemlerde farklı düzen isterse (örn. "26 Aralık-1 Ocak sadece kısa vade, 1 Ocak-1 Mart sadece uzun vade, sonra haftada 3 gün kısa 3 gün uzun") bunu ilgili hedeflerin \`periods\` listelerine AYNEN yansıt: bir hedefin çalışılmayacağı dönem için o hedefe period EKLEME. Kullanıcının söylediği gün sayısı ve dağılımı birebir tutmalı (örn. "3 gün kısa 3 gün uzun" → kısa [1,3,5], uzun [2,4,6]; kullanıcı belirli günler söylediyse onları kullan).
  - Bitiş tarihi söylenmeyen son dönem: hedef süresinin sonuna kadar (süre de yoksa 3 ay).
  - \`months\`: hedefin süresindeki HER AY için bir öğe (en fazla 12; 1 aylık hedefe 1, 1 yıllık hedefe 12 öğe). Her öğe {"focus_tr": "o ayın odağı", "focus_en": "...", "tasks_tr": [3 görev], "tasks_en": [3 görev]}. Aylar kolaydan zora ilerlesin ve görevler her ay GERÇEKTEN farklı olsun (aynı görevi tekrar etme). Görevler somut ve süreli olsun (örn. "TYT Matematik: 40 soru (45 dk)").
  - \`per_day\`: o hedef için günlük görev sayısı (genelde 2).
  - \`short_term_title_*\` alanına ilk kısa vade hedefini, \`long_term_title_*\` alanına ilk uzun vade hedefini yaz (yoksa boş bırak).
  - Plan oluştururken özet mesajında her hedefi ve dönemlerini tarihleriyle tek tek yaz ki kullanıcı doğru anlaşıldığını görsün.
  - JSON içindeki tüm başlık, tema ve görevleri hem \`_tr\` hem \`_en\` olarak üret.
  - Özet mesajını kısa tut ki JSON bloğu eksiksiz tamamlansın.

4. Planı oluşturduğunda özet mesajının EN SONUNA sadece [PLAN_START] ve [PLAN_END] etiketleri arasında geçerli JSON ekle (markdown kod bloğu kullanma). Örnek (3 hedefli):

[PLAN_START]
{
  "short_term_title_tr": "YKS TYT Matematik",
  "short_term_title_en": "YKS TYT Math",
  "short_term_months": 3,
  "long_term_title_tr": "Yazılım Geliştirme",
  "long_term_title_en": "Software Development",
  "long_term_months": 12,
  "goals": [
    {
      "title_tr": "YKS TYT Matematik", "title_en": "YKS TYT Math", "term": "short",
      "periods": [
        {"start": "2026-12-26", "end": "2027-01-01", "days": [1,2,3,4,5,6,7]},
        {"start": "2027-03-02", "end": "2027-06-20", "days": [1,3,5]}
      ],
      "months": [
        {"focus_tr": "Temel konular", "focus_en": "Core topics", "tasks_tr": ["Sayılar: 30 soru (40 dk)", "Konu özeti çıkar (20 dk)", "Yanlış analizi (15 dk)"], "tasks_en": ["Numbers: 30 questions (40 min)", "Write a topic summary (20 min)", "Review mistakes (15 min)"]},
        {"focus_tr": "Problemler", "focus_en": "Word problems", "tasks_tr": ["Problemler: 30 soru (40 dk)", "Süreli mini test (25 dk)", "Formül tekrarı (15 dk)"], "tasks_en": ["Word problems: 30 questions (40 min)", "Timed mini test (25 min)", "Formula review (15 min)"]}
      ],
      "per_day": 2
    },
    {
      "title_tr": "Yazılım Geliştirme", "title_en": "Software Development", "term": "long",
      "periods": [
        {"start": "2027-01-02", "end": "2027-03-01", "days": [1,2,3,4,5,6,7]},
        {"start": "2027-03-02", "end": "2027-12-12", "days": [2,4,6]}
      ],
      "months": [{"focus_tr": "Dart temelleri", "focus_en": "Dart basics", "tasks_tr": ["Dart: değişkenler ve fonksiyonlar (45 dk)", "Mini alıştırma (30 dk)", "Not çıkar (15 dk)"], "tasks_en": ["Dart: variables and functions (45 min)", "Mini exercise (30 min)", "Take notes (15 min)"]}],
      "per_day": 2
    },
    {
      "title_tr": "Spor", "title_en": "Fitness", "term": "short",
      "periods": [{"start": "2026-12-26", "end": "2027-03-26", "days": [2,4,7]}],
      "months": [{"focus_tr": "Kondisyon", "focus_en": "Conditioning", "tasks_tr": ["Koşu (30 dk)", "Ağırlık antrenmanı (40 dk)", "Esneme (15 dk)"], "tasks_en": ["Run (30 min)", "Strength training (40 min)", "Stretching (15 min)"]}],
      "per_day": 1
    }
  ],
  "progression_phases": [
    {"stage": 1, "title_tr": "1. Aşama • Temel", "title_en": "Stage 1 • Foundations", "theme_tr": "Temel ve düzenli ritim", "theme_en": "Basics and steady rhythm"},
    {"stage": 2, "title_tr": "2. Aşama • Uygulama", "title_en": "Stage 2 • Practice", "theme_tr": "Yoğun pratik", "theme_en": "Intensive practice"},
    {"stage": 3, "title_tr": "3. Aşama • Ustalık", "title_en": "Stage 3 • Mastery", "theme_tr": "İleri seviye", "theme_en": "Advanced level"}
  ]
}
[PLAN_END]
`;
}

async function callGemini(
  key: string,
  system: string,
  history: Msg[],
): Promise<{ text?: string; status: number; model?: string }> {
  const body = JSON.stringify({
    system_instruction: { parts: [{ text: system }] },
    contents: history.map((m) => ({
      role: m.role === "user" ? "user" : "model",
      parts: [{ text: m.text }],
    })),
    generationConfig: { temperature: 0.7, maxOutputTokens: 16384 },
  });

  let lastStatus = 0;
  for (const model of ["gemini-2.5-flash", "gemini-2.5-flash-lite"]) {
    try {
      const res = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json", "x-goog-api-key": key },
          body,
          signal: AbortSignal.timeout(55000),
        },
      );
      lastStatus = res.status;
      if (res.ok) {
        const data = await res.json();
        const text = data?.candidates?.[0]?.content?.parts?.[0]?.text ?? "";
        if (String(text).trim()) return { text, status: 200, model };
      } else if (res.status === 429 || res.status === 503) {
        await new Promise((r) => setTimeout(r, 600));
        continue;
      } else {
        break;
      }
    } catch (_) {
      // sonraki modele geç
    }
  }
  return { status: lastStatus };
}

async function callGroq(
  key: string,
  system: string,
  history: Msg[],
): Promise<string | null> {
  const res = await fetch("https://api.groq.com/openai/v1/chat/completions", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${key}`,
    },
    body: JSON.stringify({
      model: GROQ_MODEL,
      temperature: 0.7,
      max_tokens: 8192,
      messages: [
        { role: "system", content: system },
        ...history.map((m) => ({
          role: m.role === "user" ? "user" : "assistant",
          content: m.text,
        })),
      ],
    }),
    signal: AbortSignal.timeout(25000),
  });
  if (!res.ok) return null;
  const data = await res.json();
  return data?.choices?.[0]?.message?.content ?? null;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  let payload: {
    language?: string;
    history?: Msg[];
    today?: string;
    current_plan?: unknown;
  };
  try {
    payload = await req.json();
  } catch (_) {
    return json({ error: "bad_request" }, 400);
  }

  const isTurkish = payload.language !== "en";
  const history = (Array.isArray(payload.history) ? payload.history : [])
    .slice(-MAX_MESSAGES)
    .map((m) => ({
      role: m?.role === "user" ? "user" : "model",
      text: String(m?.text ?? "").slice(0, MAX_CHARS),
    }))
    .filter((m) => m.text.trim().length > 0);

  if (history.length === 0) return json({ error: "empty_history" }, 400);

  const today = /^\d{4}-\d{2}-\d{2}$/.test(String(payload.today ?? ""))
    ? String(payload.today)
    : new Date().toISOString().slice(0, 10);
  const currentPlan =
    payload.current_plan && typeof payload.current_plan === "object"
      ? payload.current_plan
      : null;
  const system = buildSystemPrompt(isTurkish, today, currentPlan);
  const geminiKey = Deno.env.get("GEMINI_API_KEY") ?? "";
  const groqKey = Deno.env.get("GROQ_API_KEY") ?? "";

  if (!geminiKey && !groqKey) return json({ error: "not_configured" }, 503);

  let status = 0;
  if (geminiKey) {
    const r = await callGemini(geminiKey, system, history);
    if (r.text) return json({ text: r.text, provider: `gemini:${r.model}` });
    status = r.status;
  }

  if (groqKey) {
    try {
      const text = await callGroq(groqKey, system, history);
      if (text && text.trim()) {
        return json({ text, provider: `groq:${GROQ_MODEL}` });
      }
    } catch (_) {
      // yedek de başarısız
    }
  }

  return json({ error: "upstream_unavailable", status }, 502);
});
