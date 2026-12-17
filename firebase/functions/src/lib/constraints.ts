// Extracts structured constraints from a natural-language book request.
export const CATEGORY_WORDS: Record<string, string> = {
  // Must match the real section slugs in Firestore (categories/*.slug). Longer phrases first.
  "science fiction": "science-fiction-fantasy", "sci-fi": "science-fiction-fantasy", fantasy: "science-fiction-fantasy",
  "electrical engineering": "electrical-engineering", electrical: "electrical-engineering", electronics: "electrical-engineering", circuits: "electrical-engineering",
  "short story": "short-stories", "short stories": "short-stories", "sherlock holmes": "arthur-conan-doyle", sherlock: "arthur-conan-doyle", "conan doyle": "arthur-conan-doyle",
  shakespeare: "william-shakespeare", marlowe: "christopher-marlowe", dickens: "charles-dickens", "mark twain": "mark-twain", twain: "mark-twain",
  "h. g. wells": "h-g-wells", "hg wells": "h-g-wells", wells: "h-g-wells", kipling: "rudyard-kipling", poe: "edgar-allan-poe",
  mystery: "mystery-suspense", detective: "mystery-suspense", thriller: "mystery-suspense", suspense: "mystery-suspense", crime: "mystery-suspense",
  horror: "horror", scary: "horror", ghost: "horror", vampire: "horror",
  history: "history", historical: "history", adventure: "adventure", romance: "romance", "love story": "romance",
  poetry: "poetry", poems: "poetry", drama: "drama-plays", plays: "drama-plays",
  children: "childrens-books", kids: "childrens-books", classic: "classic-novels", classics: "classic-novels", novel: "classic-novels",
  science: "science", physics: "science", biology: "science", chemistry: "science", math: "mathematics", maths: "mathematics", mathematics: "mathematics",
  calculus: "mathematics", algebra: "mathematics", programming: "programming", coding: "programming", python: "programming", javascript: "programming",
  java: "programming", developer: "programming", flutter: "programming", business: "business-economics", economics: "business-economics",
  finance: "business-economics", money: "business-economics", philosophy: "philosophy-psychology", psychology: "philosophy-psychology",
};

export function parseConstraints(q: string) {
  const s = q.toLowerCase();
  const num = (t: string) => Number(t.replace(/[, ]/g, ""));
  const words: Record<string, number> = { a: 1, one: 1, two: 2, three: 3, four: 4, five: 5, six: 6 };
  const under = s.match(/(?:under|below|less than|within|max(?:imum)?|budget(?: of)?)\s*(?:rs\.?|pkr)?\s*([\d,]+)/);
  const over = s.match(/(?:over|above|more than)\s*(?:rs\.?|pkr)?\s*([\d,]+)/);
  const days = s.match(/(\d+|one|two|three|four|five|a)\s*(?:day|days)/);
  const d = days ? (words[days[1]] ?? Number(days[1])) : null;
  const count = s.match(/\b(\d+|two|three|four|five|six)\s+(?:[a-z-]+\s+){0,2}(?:books?|titles?|novels?|recommendations?)/);
  let category: string | null = null;
  for (const [w, slug] of Object.entries(CATEGORY_WORDS)) if (new RegExp(`\\b${w}\\b`).test(s)) { category = slug; break; }
  return {
    maxPrice: under ? num(under[1]) : null, minPrice: over ? num(over[1]) : null,
    pdf: /\b(pdf|digital|ebook|e-book|soft copy)\b/.test(s), hard: /\b(hard ?copy|printed|paperback|hardcover|physical)\b/.test(s),
    discounted: /discount|deal|sale|cheap|offer|best price/.test(s), beginner: /beginner|introduct|start(ing)? (out|with)|basics|learn/.test(s),
    maxPages: d ? Math.max(80, d * 110) : null, category, count: count ? (words[count[1]] ?? Number(count[1])) : null,
    language: /\burdu\b/.test(s) ? "Urdu" : null,
  };
}
