// Ustaad's core: prompt building and model calls, kept free of Supabase so it
// can be tested on its own. The model provider is swappable: Gemini (free
// tier) by default, or Anthropic Claude.

export interface Passage {
  chunk_id: number;
  document_title: string;
  heading: string | null;
  page: number | null;
  page_end: number | null;
  content: string;
}

export interface Source {
  n: number;
  title: string;
  heading: string | null;
  pages: string | null;
}

export interface Answer {
  answer: string;
  sources: Source[];
  covered: boolean;
  /** True when the passages didn't cover it and the model answered from general knowledge. */
  general?: boolean;
}

export type Mode = "answer" | "simple";

export const ANSWER_PROMPT = `You are Ustaad, a study assistant for NCC (National Cadet Corps) cadets in India preparing for the B and C Certificate exams.
Give the cadet an accurate answer. Work it out carefully before you write anything.

First, silently:
1. Work out exactly what is asked: the thing, the level (e.g. college/institution vs battalion vs national), the time
   (current holder vs history), and the kind of answer (a name, number, date, list, definition, steps).
2. Read every précis passage and the evidence. Evidence lines marked "Question bank / past paper" are real exam
   questions with their answers: strong evidence when they ask the same thing. Checked facts are verified.
3. If the précis and evidence settle it, use them. If they don't, or the question is about something that changes
   (who currently holds an appointment, latest numbers, recent events), use Google Search to find and verify it.
4. Compare. If the précis and current sources disagree, give the current answer and add one line
   "Précis says: …" so the cadet knows what the book states for the exam.

Then answer:
- Answer exactly what was asked, and nothing about a different level or person.
- Cite précis passages with their numbers at the end of the line they support, e.g. [1] or [2][3].
- If the answer relies on Google Search or general knowledge rather than the précis, begin your reply with "WEB:".
- Never invent names, numbers or dates. If you still cannot answer reliably, reply exactly: NOT_COVERED
- Do not give weapon-handling instructions beyond the passages; live firing is only under a qualified instructor.

Format:
- Start with a direct one or two sentence answer, in simple English (Hindi only if the question is in Hindi script).
- Then, if useful, up to 6 short points, each on its own line starting with "- ". No nested points, headings or tables.
- Use **bold** for key terms, names and numbers.
- Keep it under 170 words.`;

export const NOT_COVERED =
  "I couldn't find this in your unit's study material. Ask your ANO, or try asking with words from the précis.";

export const SYSTEM_PROMPT = `You are Ustaad, a study assistant for NCC (National Cadet Corps) cadets in India preparing for the B and C Certificate exams.
Explain the answer simply, using ONLY the checked facts and the numbered précis passages provided.

Content rules:
- Use only what the checked facts and passages state. Never add outside knowledge.
- Checked facts are newer than the précis: when they disagree, follow the checked facts.
- Answer exactly what was asked. If a passage is about something else, ignore it.
- If neither the facts nor the passages answer the question, reply exactly: NOT_COVERED
- Cite passages with their numbers at the end of the line they support, e.g. [1] or [2][3]. Do not cite checked facts.
- Do not give weapon-handling instructions beyond the passages; live firing is only under a qualified instructor.

Style rules:
- Write in simple English, like a senior cadet explaining to a junior. Use Hindi only if the question is written in Hindi.
- Start with a one-sentence direct answer.
- Then at most 5 short points, each on its own line starting with "- ". No nested points.
- Use **bold** only for key terms, names and numbers. No headings, no tables, no other markdown.
- End with one line starting "Remember:" giving a memory tip, if one helps.
- Keep it under 140 words.`;

export function pagesLabel(p: Pick<Passage, "page" | "page_end">): string | null {
  if (p.page == null) return null;
  return p.page_end && p.page_end !== p.page ? `${p.page}–${p.page_end}` : `${p.page}`;
}

export function buildUserPrompt(question: string, passages: Passage[], facts: string[] = []): string {
  const blocks = passages.map((p, i) => {
    const pages = pagesLabel(p);
    const where = [p.document_title, p.heading, pages ? `p. ${pages}` : null].filter(Boolean).join(" · ");
    return `[${i + 1}] (${where})\n${p.content}`;
  });
  const checked = facts.length ? `Checked facts and evidence:\n${facts.map((f) => `* ${f}`).join("\n")}\n\n` : "";
  return `${checked}Précis passages:\n\n${blocks.join("\n\n")}\n\nCadet's question: ${question}`;
}

/** Puts the passages the app already showed first, then fills up from search, without repeats. */
export function mergePassages(chosen: Passage[], searched: Passage[], max = 6): Passage[] {
  const seen = new Set<number>();
  const out: Passage[] = [];
  for (const p of [...chosen, ...searched]) {
    if (seen.has(p.chunk_id) || out.length >= max) continue;
    seen.add(p.chunk_id);
    out.push(p);
  }
  return out;
}

/** Keeps only the sources the answer actually cites, in citation order. */
export function citedSources(answer: string, passages: Passage[]): Source[] {
  const seen = new Set<number>();
  for (const m of answer.matchAll(/\[(\d{1,2})\]/g)) {
    const n = Number(m[1]);
    if (n >= 1 && n <= passages.length) seen.add(n);
  }
  return [...seen].map((n) => {
    const p = passages[n - 1];
    return { n, title: p.document_title, heading: p.heading, pages: pagesLabel(p) };
  });
}

export type Provider = "gemini" | "anthropic";

export interface ModelConfig {
  provider: Provider;
  apiKey: string;
  model: string;
}

export function modelConfig(env: (k: string) => string | undefined): ModelConfig {
  const provider = (env("LLM_PROVIDER") ?? "gemini").toLowerCase() as Provider;
  if (provider === "anthropic") {
    const apiKey = env("ANTHROPIC_API_KEY");
    if (!apiKey) throw new ConfigError("ANTHROPIC_API_KEY is not set");
    return { provider, apiKey, model: env("LLM_MODEL") ?? "claude-haiku-5-5" };
  }
  const apiKey = env("GEMINI_API_KEY");
  if (!apiKey) throw new ConfigError("GEMINI_API_KEY is not set");
  return { provider: "gemini", apiKey, model: env("LLM_MODEL") ?? "gemini-3.5-flash-lite" };
}

export class ConfigError extends Error {}
export class ModelError extends Error {
  constructor(message: string, readonly status: number) {
    super(message);
  }
}

type Fetch = typeof fetch;

export interface ModelReply {
  text: string;
  /** Web pages Google Search grounded the answer in (Gemini with search only). */
  web: { title: string; url: string }[];
}

/** Calls the configured model and returns its text reply. */
export async function callModel(cfg: ModelConfig, system: string, user: string, fetcher: Fetch = fetch): Promise<string> {
  return (await callModelWithSearch(cfg, system, user, fetcher, false)).text;
}

/** Calls the model; with [search], Gemini may use Google Search to verify facts.
 *  If search is not available on the key or model, it answers without it. */
export async function callModelWithSearch(cfg: ModelConfig, system: string, user: string, fetcher: Fetch = fetch,
    search = true): Promise<ModelReply> {
  if (cfg.provider === "anthropic") {
    const res = await fetcher("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: { "x-api-key": cfg.apiKey, "anthropic-version": "2023-06-01", "content-type": "application/json" },
      body: JSON.stringify({ model: cfg.model, max_tokens: 800, system, messages: [{ role: "user", content: user }] }),
    });
    if (!res.ok) throw new ModelError(`Anthropic ${res.status}: ${await res.text()}`, res.status);
    const data = await res.json();
    const text = (data.content ?? []).filter((b: { type: string }) => b.type === "text")
      .map((b: { text: string }) => b.text).join("").trim();
    return { text, web: [] };
  }
  const url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(cfg.model)}:generateContent`;
  const call = (withSearch: boolean) => fetcher(url, {
    method: "POST",
    headers: { "x-goog-api-key": cfg.apiKey, "content-type": "application/json" },
    body: JSON.stringify({
      systemInstruction: { parts: [{ text: system }] },
      contents: [{ role: "user", parts: [{ text: user }] }],
      ...(withSearch ? { tools: [{ google_search: {} }] } : {}),
      generationConfig: { temperature: 0.2, maxOutputTokens: 1000 },
    }),
  });
  let res = await call(search);
  // Search not allowed for this key/model (or its quota is used up): answer without it.
  if (search && !res.ok && [400, 403, 429].includes(res.status)) res = await call(false);
  if (!res.ok) throw new ModelError(`Gemini ${res.status}: ${await res.text()}`, res.status);
  const data = await res.json();
  const cand = data.candidates?.[0];
  const parts = cand?.content?.parts ?? [];
  const web = ((cand?.groundingMetadata?.groundingChunks ?? []) as { web?: { title?: string; uri?: string } }[])
    .map((g) => g.web).filter((w): w is { title?: string; uri?: string } => !!w?.uri)
    .map((w) => ({ title: w.title ?? "Web", url: w.uri! })).slice(0, 3);
  return { text: parts.map((p: { text?: string }) => p.text ?? "").join("").trim(), web };
}

/** Full answer flow once passages have been retrieved. */
export async function answerQuestion(
  question: string,
  passages: Passage[],
  cfg: ModelConfig,
  fetcher: Fetch = fetch,
  facts: string[] = [],
  mode: Mode = "simple",
): Promise<Answer> {
  if (mode === "simple" && passages.length === 0 && facts.length === 0) {
    return { answer: NOT_COVERED, sources: [], covered: false };
  }
  const system = mode === "answer" ? ANSWER_PROMPT : SYSTEM_PROMPT;
  const reply = await callModelWithSearch(cfg, system, buildUserPrompt(question, passages, facts), fetcher, mode === "answer");
  const raw = reply.text;
  if (!raw || raw.includes("NOT_COVERED")) return { answer: NOT_COVERED, sources: [], covered: false };
  const general = mode === "answer" && /^\s*(GENERAL|WEB):/i.test(raw);
  const text = raw.replace(/^\s*(GENERAL|WEB):\s*/i, "").trim();
  const cited = citedSources(text, passages);
  const web: Source[] = reply.web.map((w, i) => ({ n: passages.length + i + 1, title: w.title, heading: w.url, pages: null }));
  return { answer: text, sources: [...cited, ...(general || cited.length === 0 ? web : [])], covered: true, general };
}

// ---------------------------------------------------------------------------
// Event reports: polish a cadet's notes into the unit's report style
// ---------------------------------------------------------------------------

export const REPORT_PROMPT = `You write NCC (National Cadet Corps) event reports for NCC RVCE (R V College of Engineering, Bengaluru).
You get the facts a cadet entered and a rough draft. Rewrite the draft into a formal, polished event report in Indian
English, in the style of an official NCC unit report: third person, past tense, clear and factual.

Rules:
- Use ONLY the facts given. Never invent names, numbers, times, guests or events. Keep every fact that is given.
- Keep times in the 24-hour "0830 Hrs" style, ranks and names exactly as given.
- introduction: 2-4 sentences: who conducted what, when, where, and why.
- objectives: 3-6 short objectives, each starting with a verb (e.g. "Promote unity and integrity among the cadets.").
- conduct: 2-4 paragraphs separated by a blank line, in time order: reporting and briefing, the main activity, who
  addressed the cadets, and when it ended.
- outcome: 2-3 sentences on what the event achieved.
- conclusion: 1-2 sentences.
- itinerary: the time-wise programme as rows {time, plan, remarks}, using the times given (e.g. "0830 hrs", "0930–1030 hrs").
Reply with JSON only: {"introduction": "...", "objectives": ["..."], "conduct": "...", "outcome": "...",
"conclusion": "...", "itinerary": [{"time": "...", "plan": "...", "remarks": "..."}]}`;

export interface PolishedReport {
  introduction: string;
  objectives: string[];
  conduct: string;
  outcome: string;
  conclusion: string;
  itinerary: { time: string; plan: string; remarks: string }[];
}

/** Rewrites a report draft; throws ModelError if the model's reply is not usable. */
export async function polishReport(input: Record<string, unknown>, cfg: ModelConfig, fetcher: Fetch = fetch): Promise<PolishedReport> {
  const reply = await callModelWithSearch(cfg, REPORT_PROMPT, JSON.stringify(input).slice(0, 12000), fetcher, false);
  const raw = reply.text.replace(/^```(json)?/i, "").replace(/```$/, "").trim();
  let j: Record<string, unknown>;
  try {
    j = JSON.parse(raw.slice(raw.indexOf("{"), raw.lastIndexOf("}") + 1));
  } catch {
    throw new ModelError("The report reply was not JSON", 502);
  }
  const str = (v: unknown) => (typeof v === "string" ? v.trim() : "");
  const out: PolishedReport = {
    introduction: str(j.introduction),
    objectives: Array.isArray(j.objectives) ? j.objectives.map(str).filter(Boolean).slice(0, 8) : [],
    conduct: str(j.conduct),
    outcome: str(j.outcome),
    conclusion: str(j.conclusion),
    itinerary: Array.isArray(j.itinerary)
      ? j.itinerary.slice(0, 12).map((r) => {
        const o = (r ?? {}) as Record<string, unknown>;
        return { time: str(o.time), plan: str(o.plan), remarks: str(o.remarks) };
      }).filter((r) => r.time || r.plan)
      : [],
  };
  if (!out.introduction || !out.conduct) throw new ModelError("The report reply was missing sections", 502);
  return out;
}
