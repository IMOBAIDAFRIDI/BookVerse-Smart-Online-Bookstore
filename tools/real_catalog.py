"""BookVerse real catalogue: every PDF is a genuine, freely licensed or public-domain book.
Sources: OpenStax (CC BY / CC BY-NC-SA), GoalKicker "Notes for Professionals" (CC BY-SA, compiled
from Stack Overflow Documentation), Lessons in Electric Circuits by Tony R. Kuphaldt (Design Science
License), David J. Eck (CC BY-NC-SA), Marijn Haverbeke (CC BY-NC), Project Gutenberg (public domain)."""

SECTIONS = [
 # slug, name, icon, color, tagline
 ("web-development", "Web Development", "language", "#E34F26", "HTML, CSS, JavaScript, React, Node.js"),
 ("programming", "Programming", "code", "#4F46E5", "Java, Python, C, C++, C#, Kotlin & more"),
 ("databases", "Databases & SQL", "storage", "#0EA5E9", "SQL, MySQL, PostgreSQL, MongoDB, Oracle"),
 ("mobile-development", "Mobile App Development", "phone_android", "#16A34A", "Android, iOS, React Native"),
 ("electrical-engineering", "Electrical Engineering", "bolt", "#F59E0B", "DC & AC circuits, semiconductors, digital"),
 ("computer-science", "Computer Science & IT", "memory", "#2563EB", "CS fundamentals, data science, Linux, Git"),
 ("mathematics", "Mathematics & Statistics", "functions", "#9333EA", "Calculus, statistics"),
 ("physics-science", "Physics & Science", "science", "#059669", "Physics, electricity & magnetism"),
 ("business-finance", "Business & Finance", "business_center", "#0F766E", "Finance, economics, marketing"),
 ("psychology-philosophy", "Psychology & Philosophy", "psychology", "#DB2777", "Mind, society and great thinkers"),
 ("classic-literature", "Classic Literature", "auto_stories", "#7C2D12", "World-famous novels"),
 ("childrens-books", "Children's Books", "child_care", "#F97316", "Timeless stories for young readers"),
]

GK = "https://books.goalkicker.com/{n}Book/{n}NotesForProfessionals.pdf"
GK_LIC = ("CC BY-SA 4.0", "GoalKicker.com – compiled from Stack Overflow Documentation contributors")
def gk(n, title, section, year=2018): return dict(src="pdf", url=GK.format(n=n), title=title, authors=["GoalKicker.com", "Stack Overflow contributors"], section=section, year=year, license=GK_LIC[0], credit=GK_LIC[1], publisher="GoalKicker.com")
OS = "https://assets.openstax.org/oscms-prodcms/media/documents/"
def os_(file, title, section, year, lic="CC BY-NC-SA 4.0", authors=("OpenStax",)): return dict(src="pdf", url=OS + file, title=title, authors=list(authors), section=section, year=year, license=lic, credit="OpenStax, Rice University", publisher="OpenStax")
KUP = "https://www.ibiblio.org/kuphaldt/electricCircuits/"
def kup(path, title): return dict(src="pdf", url=KUP + path, title=title, authors=["Tony R. Kuphaldt"], section="electrical-engineering", year=2007, license="Design Science License", credit="Lessons in Electric Circuits – Tony R. Kuphaldt", publisher="Open Book Project")
def gut(no, title, authors, section, year): return dict(src="gutenberg", url=f"https://www.gutenberg.org/cache/epub/{no}/pg{no}.txt", gid=no, title=title, authors=authors, section=section, year=year, license="Public domain", credit="Project Gutenberg", publisher="Project Gutenberg")

BOOKS = [
 # Web development
 gk("HTML5", "HTML5 Notes for Professionals", "web-development"),
 gk("CSS", "CSS Notes for Professionals", "web-development"),
 gk("JavaScript", "JavaScript Notes for Professionals", "web-development"),
 dict(src="pdf", url="https://eloquentjavascript.net/Eloquent_JavaScript.pdf", title="Eloquent JavaScript", authors=["Marijn Haverbeke"], section="web-development", year=2024, license="CC BY-NC 3.0", credit="Marijn Haverbeke – eloquentjavascript.net", publisher="No Starch Press (free online edition)"),
 gk("jQuery", "jQuery Notes for Professionals", "web-development"),
 gk("PHP", "PHP Notes for Professionals", "web-development"),
 gk("ReactJS", "React JS Notes for Professionals", "web-development"),
 gk("NodeJS", "Node.js Notes for Professionals", "web-development"),
 gk("Angular2", "Angular 2+ Notes for Professionals", "web-development"),
 gk("HTML5Canvas", "HTML5 Canvas Notes for Professionals", "web-development"),
 # Programming
 gk("Java", "Java Notes for Professionals", "programming"),
 dict(src="pdf", url="https://math.hws.edu/eck/cs124/downloads/javanotes9.pdf", title="Introduction to Programming Using Java", authors=["David J. Eck"], section="programming", year=2022, license="CC BY-NC-SA 4.0", credit="David J. Eck, Hobart and William Smith Colleges", publisher="Hobart and William Smith Colleges"),
 gk("Python", "Python Notes for Professionals", "programming"),
 os_("Introduction_to_Python_Programming-WEB.pdf", "Introduction to Python Programming", "programming", 2024, authors=("Udayan Das", "Aubrey Lawson", "Chris Mayfield", "Narges Norouzi")),
 gk("C", "C Notes for Professionals", "programming"),
 gk("CPlusPlus", "C++ Notes for Professionals", "programming"),
 gk("CSharp", "C# Notes for Professionals", "programming"),
 gk("Kotlin", "Kotlin Notes for Professionals", "programming"),
 gk("Ruby", "Ruby Notes for Professionals", "programming"),
 gk("Algorithms", "Algorithms Notes for Professionals", "programming"),
 gk("SpringFramework", "Spring Framework Notes for Professionals", "programming"),
 # Databases
 gk("SQL", "SQL Notes for Professionals", "databases"),
 gk("MySQL", "MySQL Notes for Professionals", "databases"),
 gk("PostgreSQL", "PostgreSQL Notes for Professionals", "databases"),
 gk("MongoDB", "MongoDB Notes for Professionals", "databases"),
 gk("MicrosoftSQLServer", "Microsoft SQL Server Notes for Professionals", "databases"),
 gk("OracleDatabase", "Oracle Database Notes for Professionals", "databases"),
 # Mobile
 gk("Android", "Android Notes for Professionals", "mobile-development"),
 gk("iOS", "iOS Developer Notes for Professionals", "mobile-development"),
 gk("Swift", "Swift Notes for Professionals", "mobile-development"),
 gk("ReactNative", "React Native Notes for Professionals", "mobile-development"),
 gk("XamarinForms", "Xamarin.Forms Notes for Professionals", "mobile-development"),
 # Electrical
 kup("DC/DC.pdf", "Lessons in Electric Circuits – Volume I: DC"),
 kup("AC/AC.pdf", "Lessons in Electric Circuits – Volume II: AC"),
 kup("Semi/SEMI.pdf", "Lessons in Electric Circuits – Volume III: Semiconductors"),
 kup("Digital/DIGI.pdf", "Lessons in Electric Circuits – Volume IV: Digital"),
 kup("Ref/REF.pdf", "Lessons in Electric Circuits – Volume V: Reference"),
 kup("Exper/EXP.pdf", "Lessons in Electric Circuits – Volume VI: Experiments"),
 gk("MATLAB", "MATLAB Notes for Professionals", "electrical-engineering"),
 os_("university-physics-volume-2_-_WEB.pdf", "University Physics Volume 2 (Electricity & Magnetism)", "electrical-engineering", 2016, authors=("Samuel J. Ling", "Jeff Sanny", "William Moebs")),
 # Computer science & IT
 os_("Introduction_To_Computer_Science_-_WEB.pdf", "Introduction to Computer Science", "computer-science", 2024, authors=("Jacques Bonnet", "Ahmed Elkhouly", "Joel Fernandes")),
 os_("Foundations_of_Information_Systems_-_WEB_oNlbGYl.pdf", "Foundations of Information Systems", "computer-science", 2025, authors=("Mahesh S. Raisinghani",)),
 os_("Principles-of-Data-Science-WEB.pdf", "Principles of Data Science", "computer-science", 2024, authors=("Dr. Shaun V. Ault", "Dr. Soohyun Nam Liao", "Larry Musolino")),
 gk("Linux", "Linux Notes for Professionals", "computer-science"),
 gk("Git", "Git Notes for Professionals", "computer-science"),
 gk("Bash", "Bash Notes for Professionals", "computer-science"),
 gk("R", "R Programming Notes for Professionals", "computer-science"),
 # Mathematics
 os_("calculus-volume-1_-_WEB.pdf", "Calculus Volume 1", "mathematics", 2016, authors=("Gilbert Strang", "Edwin Herman")),
 os_("calculus-volume-2_-_WEB.pdf", "Calculus Volume 2", "mathematics", 2016, authors=("Gilbert Strang", "Edwin Herman")),
 os_("introductory-statistics-2e_-_WEB.pdf", "Introductory Statistics 2e", "mathematics", 2023, authors=("Barbara Illowsky", "Susan Dean")),
 os_("high-school-statistics_-_WEB.pdf", "Statistics", "mathematics", 2020, lic="CC BY 4.0"),
 # Physics & science
 os_("Physics_-_WEB.pdf", "Physics", "physics-science", 2020, lic="CC BY 4.0"),
 os_("university-physics-volume-1_-_WEB.pdf", "University Physics Volume 1", "physics-science", 2016, authors=("Samuel J. Ling", "Jeff Sanny", "William Moebs")),
 dict(gut(5001, "Relativity: The Special and General Theory", ["Albert Einstein"], "physics-science", 1920)),
 dict(gut(2009, "On the Origin of Species", ["Charles Darwin"], "physics-science", 1859)),
 # Business
 os_("Principles_of_Finance_2e_-_WEB_.pdf", "Principles of Finance 2e", "business-finance", 2025, authors=("Julie Dahlquist", "Rainford Knight")),
 os_("principles-economics-3e_-_WEB.pdf", "Principles of Economics 3e", "business-finance", 2022, authors=("Steven A. Greenlaw", "David Shapiro", "Daniel MacDonald")),
 os_("principles-marketing_-_WEB.pdf", "Principles of Marketing", "business-finance", 2023, authors=("Dr. Maria Gomez Albrecht", "Dr. Mark Green")),
 os_("principles-management_-_WEB.pdf", "Principles of Management", "business-finance", 2019, authors=("David S. Bright", "Anastasia H. Cortes")),
 gut(3300, "The Wealth of Nations", ["Adam Smith"], "business-finance", 1776),
 # Psychology & philosophy
 os_("Psychology2e_WEB.pdf", "Psychology 2e", "psychology-philosophy", 2020, authors=("Rose M. Spielman", "William J. Jenkins", "Marilyn D. Lovett")),
 os_("Introduction_to_Philosophy-WEB.pdf", "Introduction to Philosophy", "psychology-philosophy", 2022, authors=("Nathan Smith",)),
 os_("introduction-sociology-3e_-_WEB.pdf", "Introduction to Sociology 3e", "psychology-philosophy", 2021, authors=("Tonja R. Conerly", "Kathleen Holmes", "Asha Lal Tamang")),
 gut(2680, "Meditations", ["Marcus Aurelius"], "psychology-philosophy", 180),
 gut(1497, "The Republic", ["Plato"], "psychology-philosophy", -375),
 gut(1232, "The Prince", ["Niccolò Machiavelli"], "psychology-philosophy", 1532),
 gut(132, "The Art of War", ["Sun Tzu"], "psychology-philosophy", -500),
 # Classics
 gut(1342, "Pride and Prejudice", ["Jane Austen"], "classic-literature", 1813),
 gut(84, "Frankenstein", ["Mary Shelley"], "classic-literature", 1818),
 gut(1661, "The Adventures of Sherlock Holmes", ["Arthur Conan Doyle"], "classic-literature", 1892),
 gut(345, "Dracula", ["Bram Stoker"], "classic-literature", 1897),
 gut(64317, "The Great Gatsby", ["F. Scott Fitzgerald"], "classic-literature", 1925),
 gut(98, "A Tale of Two Cities", ["Charles Dickens"], "classic-literature", 1859),
 gut(2701, "Moby Dick", ["Herman Melville"], "classic-literature", 1851),
 gut(1260, "Jane Eyre", ["Charlotte Brontë"], "classic-literature", 1847),
 gut(768, "Wuthering Heights", ["Emily Brontë"], "classic-literature", 1847),
 gut(35, "The Time Machine", ["H. G. Wells"], "classic-literature", 1895),
 gut(174, "The Picture of Dorian Gray", ["Oscar Wilde"], "classic-literature", 1890),
 gut(1184, "The Count of Monte Cristo", ["Alexandre Dumas"], "classic-literature", 1844),
 # Children
 gut(11, "Alice's Adventures in Wonderland", ["Lewis Carroll"], "childrens-books", 1865),
 gut(16, "Peter Pan", ["J. M. Barrie"], "childrens-books", 1911),
 gut(236, "The Jungle Book", ["Rudyard Kipling"], "childrens-books", 1894),
 gut(120, "Treasure Island", ["Robert Louis Stevenson"], "childrens-books", 1883),
 gut(55, "The Wonderful Wizard of Oz", ["L. Frank Baum"], "childrens-books", 1900),
 gut(2591, "Grimms' Fairy Tales", ["Jacob Grimm", "Wilhelm Grimm"], "childrens-books", 1812),
]
