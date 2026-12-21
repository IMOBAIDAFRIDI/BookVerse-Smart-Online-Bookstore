"""Writes intent/data/seed.jsonl – SEED examples authored by the BookVerse developers.

Provenance: hand-written, no user recordings or chats. Permitted use: training and testing the
BookVerse command classifier. Status: authored, NOT yet reviewed by an independent annotator, so
results on it are pipeline checks only. Each paraphrase group shares an id so splits can keep a
whole group on one side (no leakage)."""
import json, pathlib

G = {
  "search": [["search for python books", "find books about python", "python ki books dhundo", "پائتھن کی کتابیں تلاش کرو"],
             ["look for sherlock holmes", "sherlock holmes dhoondo", "شرلاک ہومز تلاش کرو"],
             ["search java", "java search karo", "جاوا سرچ کرو"]],
  "recommend": [["recommend me a book", "koi acchi kitab batao", "مجھے کوئی کتاب تجویز کرو", "suggest something to read"],
                ["mujhe java programming seekhni hai", "i want to learn java programming", "مجھے جاوا سیکھنی ہے"],
                ["what should i read next", "ab kya parhun", "اب کیا پڑھوں"]],
  "go_section": [["mujhe horror books ke section mein le chalo", "take me to the horror section", "ہارر سیکشن میں لے چلو", "go to horror"],
                 ["open the romance section", "romance wale section par jao", "رومانس سیکشن کھولو"],
                 ["show me history books section", "history section dikhao", "تاریخ کا سیکشن دکھاؤ"]],
  "pick_up": [["ye book uthao", "pick up this book", "یہ کتاب اٹھاؤ", "grab that book"],
              ["take the book from the shelf", "shelf se kitab utaro", "شیلف سے کتاب اتارو"]],
  "sit": [["chair par baitho", "sit on a chair", "کرسی پر بیٹھو", "find a seat"],
          ["ye book uthao aur chair par baitho", "pick up the book and sit down", "کتاب اٹھا کر بیٹھ جاؤ"]],
  "read": [["open the book", "kitab kholo", "کتاب کھولو", "start reading"],
           ["let me read it myself", "main khud parhunga", "میں خود پڑھوں گا"]],
  "resume": [["continue my last book", "pichli kitab wahan se shuru karo", "میری پچھلی کتاب جاری رکھو", "resume reading"],
             ["where did i stop", "main kahan ruka tha", "میں کہاں رکا تھا"]],
  "narrate": [["read it to me", "mujhe parh kar sunao", "مجھے پڑھ کر سناؤ", "read aloud"],
              ["read me a story", "koi kahani sunao", "کوئی کہانی سناؤ"]],
  "explain": [["mujhe ye chapter urdu mein samjhao", "explain this chapter in urdu", "یہ باب اردو میں سمجھاؤ"],
              ["summarize this chapter", "is chapter ka khulasa batao", "اس باب کا خلاصہ بتاؤ", "what does this page mean"]],
  "switch_scene": [["take me somewhere peaceful", "kisi pur sukoon jagah le chalo", "کسی پرسکون جگہ لے چلو", "change the environment"],
                   ["i want the rainy cafe", "rainy cafe mein parhna hai", "بارش والے کیفے میں لے چلو"],
                   ["switch to japanese garden", "japani bagh mein le chalo", "جاپانی باغ میں لے چلو"]],
  "stop": [["stop", "ruk jao", "رکو", "cancel that"],
           ["stop walking", "chalna band karo", "چلنا بند کرو", "never mind"]],
  "purchase": [["buy this book", "ye kitab khareedni hai", "یہ کتاب خریدنی ہے", "add it to my cart"],
               ["i want the pdf", "pdf khareedo", "پی ڈی ایف خریدنی ہے", "buy the hard copy"]],
  "unknown": [["what is the weather today", "aaj mausam kaisa hai", "آج موسم کیسا ہے"],
              ["tell me a joke", "koi latifa sunao", "کوئی لطیفہ سناؤ"],
              ["don't buy anything", "kuch mat khareedo", "کچھ مت خریدو"]],
}

def lang(t):
    if any("\u0600" <= ch <= "\u06ff" for ch in t): return "ur"
    roman = {"karo", "mujhe", "kitab", "jao", "dhundo", "batao", "chalo", "hai", "mein", "par", "ko", "ka", "ki", "se", "aaj", "kuch", "mat", "ye", "wahan", "kahan", "main"}
    return "roman_ur" if any(w in roman for w in t.split()) else "en"

out = pathlib.Path(__file__).with_name("seed.jsonl")
with out.open("w", encoding="utf-8") as f:
    for intent, groups in G.items():
        for gi, g in enumerate(groups):
            for t in g:
                f.write(json.dumps({"text": t, "intent": intent, "lang": lang(t), "group": f"{intent}-{gi}", "source": "seed-authored", "reviewed": False}, ensure_ascii=False) + "\n")
print("wrote", out)
