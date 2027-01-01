// What's on the Kindle people can try: somebody's month, made up. The books are all out of
// copyright, the manga don't exist, and the covers are drawn here.
import { Table, bytes, md5, toLua } from "./lua.js";

const day = (n) => { const d = new Date(); d.setDate(d.getDate() + n); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`; };
const now = () => Math.floor(Date.now() / 1000);
const ROOT = "/mnt/us/documents/Tindle/";

const TEXT = {
  "Alice in Wonderland": ["Down the Rabbit-Hole", "Alice was beginning to get very tired of sitting by her sister on the bank, and of having nothing to do: once or twice she had peeped into the book her sister was reading, but it had no pictures or conversations in it, “and what is the use of a book,” thought Alice, “without pictures or conversations?”",
    "So she was considering in her own mind (as well as she could, for the hot day made her feel very sleepy and stupid), whether the pleasure of making a daisy-chain would be worth the trouble of getting up and picking the daisies, when suddenly a White Rabbit with pink eyes ran close by her.",
    "There was nothing so very remarkable in that; nor did Alice think it so very much out of the way to hear the Rabbit say to itself, “Oh dear! Oh dear! I shall be late!” But when the Rabbit actually took a watch out of its waistcoat-pocket, and looked at it, and then hurried on, Alice started to her feet.",
    "In another moment down went Alice after it, never once considering how in the world she was to get out again."],
  "Moby-Dick": ["Loomings", "Call me Ishmael. Some years ago, never mind how long precisely, having little or no money in my purse, and nothing particular to interest me on shore, I thought I would sail about a little and see the watery part of the world.",
    "It is a way I have of driving off the spleen and regulating the circulation. Whenever I find myself growing grim about the mouth; whenever it is a damp, drizzly November in my soul; then, I account it high time to get to sea as soon as I can.",
    "There is nothing surprising in this. If they but knew it, almost all men in their degree, some time or other, cherish very nearly the same feelings towards the ocean with me."],
  Walden: ["Economy", "When I wrote the following pages, or rather the bulk of them, I lived alone, in the woods, a mile from any neighbor, in a house which I had built myself, on the shore of Walden Pond, in Concord, Massachusetts, and earned my living by the labor of my hands only.",
    "I lived there two years and two months. At present I am a sojourner in civilized life again.", "I went to the woods because I wished to live deliberately, to front only the essential facts of life, and see if I could not learn what it had to teach."],
  "The Time Machine": ["Introduction", "The Time Traveller (for so it will be convenient to speak of him) was expounding a recondite matter to us. His grey eyes shone and twinkled, and his usually pale face was flushed and animated.",
    "The fire burned brightly, and the soft radiance of the incandescent lights in the lilies of silver caught the bubbles that flashed and passed in our glasses.", "“You must follow me carefully. I shall have to controvert one or two ideas that are almost universally accepted.”"],
};
//        title, author, how far, days since, size, cover: drawing, paper, ink
const BOOKS = [
  ["Alice in Wonderland", "Lewis Carroll", 0.62, 0, 410, "d-cat", 205, 40], ["Moby-Dick", "Herman Melville", 0.31, 2, 1900, "sea/boat", 60, 245], ["Walden", "Henry David Thoreau", 0.18, 9, 900, "cabin", 170, 25],
  ["The Time Machine", "H. G. Wells", 0, 0, 300, "d-clock", 90, 240], ["Around the World in Eighty Days", "Jules Verne", 0, 0, 700, "d-globe"], ["Frankenstein", "Mary Shelley", 0, 0, 800], ["Pride and Prejudice", "Jane Austen", 0, 0, 1200], ["The Odyssey", "Homer", 0, 0, 1500], ["Dubliners", "James Joyce", 0, 0, 600],
  ["The Wind in the Willows", "Kenneth Grahame", 0, 0, 500], ["Kim", "Rudyard Kipling", 0, 0, 900], ["Treasure Island", "Robert Louis Stevenson", 0, 0, 600], ["The Hound of the Baskervilles", "Arthur Conan Doyle", 1, 21, 500, "d-lamp"], ["The Secret Garden", "Frances Hodgson Burnett", 1, 40, 700, "d-plant"], ["Dracula", "Bram Stoker", 1, 66, 1500], ["Emma", "Jane Austen", 1, 90, 1400], ["Peter Pan", "J. M. Barrie", 1, 120, 400],
];
const MANGA = [["Paper Lanterns", 34, 12, 1], ["Last Train to Hoshimi", 128, 0, 0], ["The Night Post", 9, 9, 30], ["Tea at the Lighthouse", 61, 0, 0]];
const ARTICLES = ["How to Fold a Map", "The Quiet Return of Small Radios"];

export function demo() {
  const files = {}, books = {}, marks = {}, reading = {}, put = (o) => toLua(o), covers = new Map(), about = {}, today = day(0);
  const add = (relative, size, rec, cover) => { files[bytes(ROOT + relative)] = { data: "", size: size * 1000, at: now() - 9e6 }; const id = md5(bytes(relative)).slice(0, 16); books[id] = { name: relative.split("/").pop(), at: now(), read: 0, ...rec }; if (cover) { covers.set(id, cover); files["/koreader/tindle/covers/" + id] = { data: "", size: 1, at: 1 }; } return id; };
  for (const [title, author, read, ago, size, art, paper = 200, ink = 30] of BOOKS) {
    add(`Books/${title}.epub`, size, { shelf: "books", title, author, read, on: read ? now() - ago * 86400 - 3600 : undefined }, art && { title, author, art, paper, ink });
    about[title] = { title, by: author, chapter: TEXT[title]?.[0], text: TEXT[title]?.slice(1) ?? [`This is where ${title} would open. On a real Kindle, KOReader draws the pages, and Tindle OS keeps your place, your minutes and your marks.`, "Tap the top or the bottom edge for the menu. Try the text size, the font and the light. Then tap Tindle to go home."] };
  }
  for (const [series, n, done, ago] of MANGA) for (let i = 1; i <= n; i++) {
    add(`Manga/${series}/${series} Ch. ${i}.cbz`, 20000, { shelf: "manga", series, number: i, label: String(i), read: i <= done ? 1 : i === done + 1 && done ? 0.4 : 0, on: i <= done + 1 && done ? now() - ago * 86400 - 86400 * 2 * (done - i) : undefined }, i === 1 && { title: series, author: "", art: { "Paper Lanterns": "d-lamp", "Last Train to Hoshimi": "d-star", "The Night Post": "d-plane", "Tea at the Lighthouse": "d-mug" }[series], paper: 235, ink: 25 });
  }
  add("Artifacts/Bird quiz.pdf", 90000, { shelf: "artifacts", title: "Bird quiz" }); about["Bird quiz"] = { title: "Bird quiz", text: ["A page you made yourself arrives like this. On the real Kindle its buttons can be tapped, and each one opens the page it leads to."] };
  for (const title of ARTICLES) { add(`Articles/${title}.epub`, 60, { shelf: "articles", title }); about[title] = { title, text: ["Articles you send from your website arrive as small books like this one, without the adverts and the pop-ups."] }; }

  const things = {
    a: { text: "Call the dentist", kind: "todo", day: today, time: "10:30" }, b: { text: "Buy stamps", kind: "todo", day: today }, c: { text: "Water the plants", kind: "todo", day: today }, d: { text: "Book train tickets", kind: "todo", day: day(3) }, e: { text: "Dinner at Mira's", kind: "todo", day: day(5), time: "19:00" },
    r: { text: "Read", kind: "habit", day: day(-200), auto: "read" }, s: { text: "Stretch", kind: "habit", day: day(-160) }, g: { text: "Swim", kind: "habit", day: day(-120), on: "246" },
  };
  Object.entries(things).forEach(([id, t], i) => { t.id = id; t.at = now() - 5000 + i; });
  let seed = 11; const roll = () => (seed = (seed * 48271) % 2147483647) / 2147483647;
  for (let n = -363; n <= 0; n++) {
    const d = day(n), often = 0.5 + 0.3 * Math.sin(n / 40);
    if (n < 0 && (roll() < often || n > -12)) reading[d] = { title: BOOKS[Math.floor(roll() * 5)][0], seconds: Math.round(300 + roll() ** 2 * 4200), at: now() };
    if (n < 0 && n >= -200 && reading[d]) marks[`r|${d}`] = { done: true, at: now() };
    if (n < 0 && n >= -160 && roll() < (n > -9 ? 1 : 0.66)) marks[`s|${d}`] = { done: true, at: now() };
    if (n < 0 && n >= -120 && [1, 3, 5].includes(new Date(d + "T12:00").getDay()) && roll() < 0.85) marks[`g|${d}`] = { done: true, at: now() };
  }
  marks[`b|${today}`] = { done: true, at: now() };
  const highlights = { 1: { text: "I went to the woods because I wished to live deliberately, to front only the essential facts of life.", book: "Walden", author: "Henry David Thoreau", at: 1 }, 2: { text: "Whenever it is a damp, drizzly November in my soul, I account it high time to get to sea as soon as I can.", book: "Moby-Dick", author: "Herman Melville", at: 1 } };
  const all = (o) => new Table(null, [["all", put(o)]]);
  const settings = {
    "tindle.lua": new Table(null, [["shown_way_home", true], ["sleep_screen", true], ["power", put(Array.from({ length: 20 }, (_, i) => [now() - (20 - i) * 43200, 100 - i, 0, i % 2 ? "awake" : "asleep"]))], ["sudoku_stats", put({ best: [401, 733], solved: [6, 2], days: { [day(-1)]: true, [day(-2)]: true } })]]),
    "tindle-things.lua": all(things), "tindle-marks.lua": all(marks), "tindle-reading.lua": all(reading), "tindle-books.lua": all(books), "tindle-highlights.lua": all(highlights), "tindle-settings.lua": all({ calendar: { look: "valley", at: 1 }, sleep: { show: "month", at: 1 } }), "tindle-words.lua": all({}), "tindle-events.lua": all({ x: { text: "Team lunch", day: day(1), time: "12:30" } }),
    reader: new Table(null, [["home_dir", "/mnt/us/documents"], ["lastfile", bytes(ROOT + "Books/Alice in Wonderland.epub")], ["copt_font_size", 24]]),
  };
  // One surprise the first time somebody taps Sync.
  const news = [["Meditations", "Marcus Aurelius"], ["Little Women", "Louisa May Alcott"]];
  return {
    settings, files, site: "your-own.website", synced: Math.max(now() - 7400, Math.ceil(new Date().setHours(0, 0, 1) / 1000)), // always today, or it would sync by itself and spoil the surprise
    book: (file) => { const name = file.split("/").pop().replace(/\.\w+$/, ""); return about[name] ?? { title: name, text: ["This is where your book would open."] }; },
    sync(kindle) { const got = news.splice(0, 1).map(([title, author]) => { kindle?.files.set(bytes(`${ROOT}Books/${title}.epub`), { data: "", size: 500000, at: now() }); about[title] = { title, by: author, text: [`${title} just arrived from the website. That's all sending a book takes.`] }; return { name: title }; }); return got; },
    covers: (id, tools) => { const c = covers.get(id); return c && cover(c, tools); },
  };
}

// A plain cloth cover with one drawing on it.
export function cover({ title, author, art, paper, ink }, { pad, font, pictures }) {
  const c = pad(400, 600), g = (v) => `rgb(${v} ${v} ${v})`;
  c.fillStyle = g(paper); c.fillRect(0, 0, 400, 600);
  c.strokeStyle = c.fillStyle = g(ink); c.lineWidth = 3; c.strokeRect(20, 20, 360, 560);
  c.textAlign = "center"; let size = 52; const words = title.split(" "); let lines;
  do { c.font = font("Display", size); lines = [""]; for (const w of words) { const more = (lines.at(-1) + " " + w).trim(); if (c.measureText(more).width > 268 && lines.at(-1)) lines.push(w); else lines[lines.length - 1] = more; } size -= 4; } while ((lines.length > 3 || lines.some((l) => c.measureText(l).width > 272)) && size > 24);
  lines.forEach((l, i) => c.fillText(l, 168, 92 + i * (size + 12)));
  c.font = font("Text", 24); c.fillText(author, 200, 552);
  const img = pictures.get(art);
  if (img) { const t = pad(260, 260), w = (230 * img.naturalWidth) / img.naturalHeight; t.drawImage(img, 130 - w / 2, 15, w, 230); const d = t.getImageData(0, 0, 260, 260); for (let i = 0; i < d.data.length; i += 4) { const v = ink + ((paper - ink) * d.data[i]) / 255; d.data[i] = d.data[i + 1] = d.data[i + 2] = v; } t.putImageData(d, 0, 0); c.drawImage(t.canvas, 70, 262); }
  return c;
}
