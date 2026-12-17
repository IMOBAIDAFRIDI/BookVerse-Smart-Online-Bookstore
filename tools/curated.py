import json, sys, time, urllib.request, urllib.parse, concurrent.futures as cf
C = {
"Fiction":["To Kill a Mockingbird|Harper Lee","The Great Gatsby|F. Scott Fitzgerald","Pride and Prejudice|Jane Austen","The Alchemist|Paulo Coelho","The Kite Runner|Khaled Hosseini","Life of Pi|Yann Martel","The Book Thief|Markus Zusak","One Hundred Years of Solitude|Gabriel Garcia Marquez","The Catcher in the Rye|J. D. Salinger"],
"Non-Fiction":["Sapiens|Yuval Noah Harari","Educated|Tara Westover","Outliers|Malcolm Gladwell","Freakonomics|Steven Levitt","The Tipping Point|Malcolm Gladwell","Guns, Germs, and Steel|Jared Diamond","Factfulness|Hans Rosling","Quiet|Susan Cain"],
"Mystery":["The Hound of the Baskervilles|Arthur Conan Doyle","Murder on the Orient Express|Agatha Christie","And Then There Were None|Agatha Christie","The Girl with the Dragon Tattoo|Stieg Larsson","Gone Girl|Gillian Flynn","The Da Vinci Code|Dan Brown","The Silent Patient|Alex Michaelides","A Study in Scarlet|Arthur Conan Doyle","The Big Sleep|Raymond Chandler"],
"Horror":["Dracula|Bram Stoker","Frankenstein|Mary Shelley","The Shining|Stephen King","It|Stephen King","The Haunting of Hill House|Shirley Jackson","The Strange Case of Dr. Jekyll and Mr. Hyde|Robert Louis Stevenson","Carrie|Stephen King","The Exorcist|William Peter Blatty"],
"History":["The Silk Roads|Peter Frankopan","A People's History of the United States|Howard Zinn","The Guns of August|Barbara Tuchman","SPQR|Mary Beard","The Rise and Fall of the Third Reich|William L. Shirer","Freedom at Midnight|Larry Collins","The Muqaddimah|Ibn Khaldun","The Anarchy|William Dalrymple","India After Gandhi|Ramachandra Guha"],
"Science":["A Brief History of Time|Stephen Hawking","Cosmos|Carl Sagan","The Selfish Gene|Richard Dawkins","The Gene|Siddhartha Mukherjee","The Origin of Species|Charles Darwin","Astrophysics for People in a Hurry|Neil deGrasse Tyson","The Elegant Universe|Brian Greene","Silent Spring|Rachel Carson"],
"Technology":["The Innovators|Walter Isaacson","Steve Jobs|Walter Isaacson","Hackers|Steven Levy","The Soul of a New Machine|Tracy Kidder","Zero to One|Peter Thiel","The Code Book|Simon Singh","Code|Charles Petzold","The Shallows|Nicholas Carr"],
"Programming":["Clean Code|Robert C. Martin","The Pragmatic Programmer|Andrew Hunt","Design Patterns|Erich Gamma","Introduction to Algorithms|Thomas H. Cormen","Refactoring|Martin Fowler","Code Complete|Steve McConnell","Eloquent JavaScript|Marijn Haverbeke","Structure and Interpretation of Computer Programs|Harold Abelson","The C Programming Language|Brian W. Kernighan"],
"Artificial Intelligence":["Artificial Intelligence: A Modern Approach|Stuart Russell","Life 3.0|Max Tegmark","Superintelligence|Nick Bostrom","Deep Learning|Ian Goodfellow","Human Compatible|Stuart Russell","The Master Algorithm|Pedro Domingos","AI Superpowers|Kai-Fu Lee","Hands-On Machine Learning with Scikit-Learn|Aurelien Geron"],
"Business":["Good to Great|Jim Collins","The Lean Startup|Eric Ries","Built to Last|Jim Collins","The Innovator's Dilemma|Clayton Christensen","Start with Why|Simon Sinek","The 7 Habits of Highly Effective People|Stephen R. Covey","Blue Ocean Strategy|W. Chan Kim","Shoe Dog|Phil Knight"],
"Finance":["Rich Dad Poor Dad|Robert Kiyosaki","The Intelligent Investor|Benjamin Graham","The Psychology of Money|Morgan Housel","The Richest Man in Babylon|George S. Clason","A Random Walk Down Wall Street|Burton Malkiel","The Little Book of Common Sense Investing|John C. Bogle","Your Money or Your Life|Vicki Robin","The Millionaire Next Door|Thomas J. Stanley"],
"Psychology":["Thinking, Fast and Slow|Daniel Kahneman","Influence|Robert B. Cialdini","Man's Search for Meaning|Viktor E. Frankl","Flow|Mihaly Csikszentmihalyi","Predictably Irrational|Dan Ariely","Emotional Intelligence|Daniel Goleman","The Man Who Mistook His Wife for a Hat|Oliver Sacks","Mindset|Carol S. Dweck"],
"Self Development":["Atomic Habits|James Clear","How to Win Friends and Influence People|Dale Carnegie","The Power of Habit|Charles Duhigg","Deep Work|Cal Newport","The Subtle Art of Not Giving a F*ck|Mark Manson","Ikigai|Hector Garcia","Meditations|Marcus Aurelius","Grit|Angela Duckworth"],
"Islamic Books":["The Sealed Nectar|Safiur Rahman Mubarakpuri","Muhammad: His Life Based on the Earliest Sources|Martin Lings","Riyad as-Salihin|Al-Nawawi","The Forty Hadith|Al-Nawawi","Don't Be Sad|Aaidh ibn Abdullah al-Qarni","Reclaim Your Heart|Yasmin Mogahed","The Reconstruction of Religious Thought in Islam|Muhammad Iqbal","In the Footsteps of the Prophet|Tariq Ramadan","Purification of the Heart|Hamza Yusuf"],
"Educational Books":["Oxford Advanced Learner's Dictionary|A. S. Hornby","English Grammar in Use|Raymond Murphy","Word Power Made Easy|Norman Lewis","Calculus|James Stewart","Fundamentals of Physics|David Halliday","Campbell Biology|Neil A. Campbell","The Elements of Style|William Strunk","How to Read a Book|Mortimer J. Adler"],
"Children's Books":["Charlotte's Web|E. B. White","The Little Prince|Antoine de Saint-Exupery","Matilda|Roald Dahl","Harry Potter and the Philosopher's Stone|J. K. Rowling","The Very Hungry Caterpillar|Eric Carle","Alice's Adventures in Wonderland|Lewis Carroll","The Jungle Book|Rudyard Kipling","Charlie and the Chocolate Factory|Roald Dahl","Where the Wild Things Are|Maurice Sendak"],
"Urdu Literature":["Raja Gidh|Bano Qudsia","Aangan|Khadija Mastoor","Udas Naslain|Abdullah Hussain","Aag Ka Darya|Qurratulain Hyder","Diwan-e-Ghalib|Mirza Ghalib","Bang-e-Dra|Muhammad Iqbal","Peer-e-Kamil|Umera Ahmed","Shahab Nama|Qudratullah Shahab","Toba Tek Singh|Saadat Hasan Manto"],
"English Literature":["Great Expectations|Charles Dickens","Jane Eyre|Charlotte Bronte","Wuthering Heights|Emily Bronte","Hamlet|William Shakespeare","Nineteen Eighty-Four|George Orwell","Animal Farm|George Orwell","Middlemarch|George Eliot","Mrs Dalloway|Virginia Woolf","Lord of the Flies|William Golding"],
"Biography":["The Diary of a Young Girl|Anne Frank","Long Walk to Freedom|Nelson Mandela","I Am Malala|Malala Yousafzai","The Autobiography of Malcolm X|Malcolm X","Wings of Fire|A. P. J. Abdul Kalam","Becoming|Michelle Obama","Einstein: His Life and Universe|Walter Isaacson","Jinnah of Pakistan|Stanley Wolpert"],
"Philosophy":["The Republic|Plato","Thus Spoke Zarathustra|Friedrich Nietzsche","Beyond Good and Evil|Friedrich Nietzsche","Sophie's World|Jostein Gaarder","The Prince|Niccolo Machiavelli","Candide|Voltaire","Critique of Pure Reason|Immanuel Kant","The Consolation of Philosophy|Boethius","Tao Te Ching|Laozi"],
}
URDU={"Raja Gidh","Aangan","Aag Ka Darya","Diwan-e-Ghalib","Bang-e-Dra","Peer-e-Kamil","Shahab Nama","Toba Tek Singh"}
def look(cat,entry):
    t,a=entry.split("|")
    url="https://openlibrary.org/search.json?"+urllib.parse.urlencode({"title":t,"author":a,"limit":5,"fields":"key,title,author_name,isbn,cover_i,first_publish_year,publisher,number_of_pages_median,ebook_access,subject"})
    for i in range(3):
        try: d=json.load(urllib.request.urlopen(url,timeout=40)); break
        except Exception as e: time.sleep(2); d={"docs":[]}
    docs=[x for x in d.get("docs",[]) if x.get("cover_i")] or d.get("docs",[])
    doc=docs[0] if docs else {}
    isb=[i for i in doc.get("isbn",[]) if len(i)==13 and i[:3] in("978","979")]
    subj=[s for s in (doc.get("subject") or []) if len(s)<30][:6]
    return dict(category=cat,title=t,authors=[a],cover_id=doc.get("cover_i"),isbn13=isb[0] if isb else None,
      year=doc.get("first_publish_year"),publisher=(doc.get("publisher") or [None])[0],pages=doc.get("number_of_pages_median"),
      ol_key=doc.get("key"),public_domain=doc.get("ebook_access")=="public" and (doc.get("first_publish_year") or 3000)<1929,
      language="Urdu" if t in URDU else "English",subjects=subj,found=bool(doc))
jobs=[(c,e) for c,l in C.items() for e in l]
with cf.ThreadPoolExecutor(6) as ex: res=list(ex.map(lambda j: look(*j), jobs))
json.dump(res,open(sys.argv[1],"w"),indent=1,ensure_ascii=False)
print(len(res),"found",sum(r["found"] for r in res),"cover",sum(bool(r["cover_id"]) for r in res),"isbn",sum(bool(r["isbn13"]) for r in res))
