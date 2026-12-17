# AI integration (Gemini on Vertex AI)

## Setup
- The `assistant` Cloud Function calls **Vertex AI Gemini 2.5 Flash** with the function's own service account. There is **no API key** anywhere.
- To enable it, turn on the Vertex AI API in the project (Blaze).
- Options live in *Admin → Settings & AI* under `ai_assistant`: `{"enabled": true, "model": "gemini-3.5-flash (falls back to gemini-3.1-flash-lite; gemini-2.5-flash was retired on 16 Oct 2026)", "max_recommendations": 6}`.

## How it stays honest
1. **Constraint parsing** (`src/lib/constraints.ts`) extracts:
   - budget ("under Rs. 2,000");
   - format (PDF or hard copy);
   - section ("mystery", "Flutter" → Programming);
   - reading time ("finish in three days" → at most 330 pages);
   - "discounted", "beginner", and the number of books wanted.
2. **Retrieval** builds a pool of up to 30 **real** catalogue books from Firestore, with their real prices and stock.
3. **Generation** sends Gemini only that pool and asks for JSON. The instructions are to recommend only from the list and to quote prices exactly.
4. **Validation** discards any book id that is not in the pool.
5. **Fallback.** If Gemini errors, times out or returns nothing valid, the function returns the database ranking. If the function itself is unreachable, the app falls back to on-device catalogue search.

## AI summaries
- Shown only for books with `ai_summary_allowed`.
- The model is asked for a short, spoiler-free overview and told not to invent quotes or awards.

## Example queries
| Query | Parsed constraints |
|---|---|
| Recommend a mystery book under Rs. 2,000 | section = mystery-suspense, max 2,000 |
| I want to learn Flutter as a beginner | section = programming, beginner |
| Suggest five historical books available in PDF format | section = history, PDF, 5 |
| Find me the best discounted programming books | programming, sort by discount |
| I want a book that I can finish in three days | ≤ 330 pages |

These queries are covered by `firebase/functions/src/test/constraints.test.ts`.
