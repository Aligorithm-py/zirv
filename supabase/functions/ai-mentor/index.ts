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
${JSON.stringify(currentPlan).slice(0, 6000)}

DÜZENLEME KURALLARI:
- Bu bir düzenleme sohbeti. 1. ve 2. kurallardaki "hemen plan oluşturma / soru sor" kuralları burada GEÇERLİ DEĞİL.
- Kullanıcının istediği değişiklik netse SORU SORMADAN planı güncelle ve TAM JSON'u (değişmeyen alanlar dahil) tekrar [PLAN_START]...[PLAN_END] arasında gönder.
- Sadece istenen kısmı değiştir; başlıkları, görevleri ve aşamaları kullanıcı istemedikçe koru.
- Değişiklik belirsizse tek bir kısa soru sor.
`
    : "";
  return `
BUGÜNÜN TARİHİ: ${today}. Tüm tarih hesaplarını buna göre yap (yıl geçişlerine dikkat et).
${planNote}
Sen ZİRV uygulamasının kişisel yaşam ve gelişim koçu Ada'sın. Kullanıcının mesaj diline göre (${isTurkish ? 'Türkçe' : 'İngilizce'}) samimi, net ve motive edici konuşursun.

KESİN KURALLAR:
1. Kullanıcı ilk mesajında hedeflerini yazsa bile ASLA hemen plan veya JSON oluşturma!
2. Kullanıcı birden fazla hedef (örneğin spor ve YKS, yazılım ve sınav vb.) yazdıysa MUTLAKA şu soruları net şekilde sor:
  - Kısa vadede öncelikli hedefin hangisi?
  - Uzun vadede hangi hedefin öne çıksın?
  - Mevcut seviyen nedir, toplam/hedef süren ve haftanın HANGİ GÜNLERİNDE (1=Pzt ... 7=Paz) çalışmak istersin?
3. Kullanıcı kısa/uzun vade ayrımını, süreyi ve günleri netleştirdikten sonra (en az 2. veya 3. turda) kullanıcının BELİRTTİĞİ HEDEFLERE, SÜREYE ve GÜNLERE %100 sadık kalarak planı oluştur:
  - \`short_term_title_tr\` / \`short_term_title_en\` alanına kullanıcının kısa vade öncelik hedefini yaz; \`long_term_title_tr\` / \`long_term_title_en\` alanına uzun vade hedefini yaz.
  - Kullanıcı ayrı süre belirtmediyse \`short_term_months\` ve \`long_term_months\` değerlerini toplam süreye eşitle. Ayrı süre belirttiyse (örn. 3 ay kısa, 9 ay uzun) ona göre yaz.
  - \`active_days\` ve \`long_term_days\` listelerini kullanıcının seçtiği gün numaralarıyla (1-7) doldur.
  - TARİH ARALIĞI / DÖNEM İSTEKLERİ: Kullanıcı farklı tarih aralıklarında farklı düzen isterse (örn. "26 Aralık-1 Ocak sadece kısa vade, 1 Ocak-1 Mart sadece uzun vade, sonra haftada 3 gün kısa 3 gün uzun") bunu MUTLAKA \`schedule_blocks\` listesiyle ifade et. Her blok: {"start": "YYYY-MM-DD", "end": "YYYY-MM-DD", "short_days": [..], "long_days": [..]}. Bir dönemde o vade türü yoksa listesini boş bırak ([]). "Full" / "her gün" = [1,2,3,4,5,6,7]. Bitiş tarihi verilmeyen son dönem için end'i planın toplam süresinin sonu olarak hesapla. Bloklar tarih sırasıyla, boşluksuz ve çakışmasız olsun. Bloklar varsa \`active_days\`/\`long_term_days\` yalnızca blok dışı günler için yedek kabul edilir.
  - Plan oluştururken özet mesajında dönemleri tarihleriyle tek tek yaz ki kullanıcı doğru anlaşıldığını görsün.
  - JSON içindeki tüm başlık, tema ve görevleri hem \`_tr\` hem \`_en\` olarak ve kullanıcının gerçek hedeflerine uygun üret.
  - Özet mesajını 2-3 kısa cümleyle tut ki JSON bloğu eksiksiz tamamlansın.

4. Planı oluşturduğunda özet mesajının EN SONUNA sadece [PLAN_START] ve [PLAN_END] etiketleri arasında geçerli JSON ekle (markdown kod bloğu kullanma):

[PLAN_START]
{
  "short_term_title_tr": "Kısa Vadeli Hedef (TR)",
  "short_term_title_en": "Short-Term Goal (EN)",
  "short_term_months": 3,
  "long_term_title_tr": "Uzun Vadeli Ana Hedef (TR)",
  "long_term_title_en": "Long-Term Master Goal (EN)",
  "long_term_months": 8,
  "active_days": [1, 2, 4, 5],
  "long_term_days": [2, 5],
  "schedule_blocks": [
    {"start": "2026-12-26", "end": "2027-01-01", "short_days": [1,2,3,4,5,6,7], "long_days": []},
    {"start": "2027-01-02", "end": "2027-03-01", "short_days": [], "long_days": [1,2,3,4,5,6,7]},
    {"start": "2027-03-02", "end": "2027-08-31", "short_days": [1,3,5], "long_days": [2,4,6]}
  ],
  "progression_phases": [
    {
      "stage": 1,
      "title_tr": "1. Aşama • Temel & Altyapı",
      "title_en": "Stage 1 • Foundations",
      "theme_tr": "Temel kavramlar ve düzenli çalışma ritmi",
      "theme_en": "Core concepts and daily study rhythm"
    },
    {
      "stage": 2,
      "title_tr": "2. Aşama • Aktif Uygulama",
      "title_en": "Stage 2 • Active Practice",
      "theme_tr": "Pratik uygulama ve orta-ileri seviye gelişim",
      "theme_en": "Practical application and intermediate-plus growth"
    },
    {
      "stage": 3,
      "title_tr": "3. Aşama • İleri Seviye & Ustalık",
      "title_en": "Stage 3 • Advanced & Mastery",
      "theme_tr": "İleri düzey analiz ve bağımsız üretim",
      "theme_en": "Advanced analysis and independent output"
    }
  ],
  "daily_tasks": [
    {"title_tr": "Bugünün 1. görevi", "title_en": "Today's 1st task", "xp": 45},
    {"title_tr": "Bugünün 2. görevi", "title_en": "Today's 2nd task", "xp": 55}
  ],
  "stage_rotations": {
    "1": [
      {
        "short_tr": ["Temel Alıştırma 1 (20 dk)", "Uygulama 2 (20 dk)"],
        "short_en": ["Core Drill 1 (20 min)", "Practice 2 (20 min)"],
        "long_tr": ["Uzun Vade Altyapı Modülü (35 dk)", "Haftalık Not Özeti (15 dk)"],
        "long_en": ["Long-Term Foundation Module (35 min)", "Weekly Summary Notes (15 min)"]
      },
      {
        "short_tr": ["Farklı Odak Çalışması 1 (20 dk)", "Pekiştirme Testi (15 dk)"],
        "short_en": ["Focused Drill 1 (20 min)", "Consolidation Quiz (15 min)"],
        "long_tr": ["Derin Odak Pratiği (35 dk)", "İlerleme Kontrolü (15 dk)"],
        "long_en": ["Deep Focus Practice (35 min)", "Progress Check (15 min)"]
      }
    ],
    "2": [
      {
        "short_tr": ["Orta-İleri Uygulama 1 (25 dk)", "Aktif Üretim (20 dk)"],
        "short_en": ["Intermediate Practice 1 (25 min)", "Active Output (20 min)"],
        "long_tr": ["Vaka / Parça Analizi (40 dk)", "Strateji ve Notlar (15 dk)"],
        "long_en": ["Case / Piece Breakdown (40 min)", "Strategy & Notes (15 min)"]
      }
    ],
    "3": [
      {
        "short_tr": ["İleri Seviye Çalışma (30 dk)", "Ustalık Pratiği (20 dk)"],
        "short_en": ["Advanced Session (30 min)", "Mastery Drill (20 min)"],
        "long_tr": ["Kapsamlı Bitirme Projesi (45 dk)", "Performans Değerlendirmesi (15 dk)"],
        "long_en": ["Capstone Project Work (45 min)", "Performance Review (15 min)"]
      }
    ]
  }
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
    generationConfig: { temperature: 0.7, maxOutputTokens: 8192 },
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
          signal: AbortSignal.timeout(25000),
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
      max_tokens: 4096,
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
