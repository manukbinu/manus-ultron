/** Latin and Arabic words. */
export const WORDS = /[a-z0-9'\u0620-\u06d3]+/g;

/** Mostly Arabic letters (an Arabic name in an English sentence doesn't count). */
export function isArabic(text: string): boolean {
  const arabic = (text.match(/[\u0620-\u064a\u0671-\u06d3]/g) ?? []).length;
  return arabic > 0 && arabic * 2 >= (text.match(/[a-z]/gi) ?? []).length;
}

// Saying just one of these while Ultron talks stops it, with no reply.
export const STOP_WORDS = /^\s*(ok(ay)?\s+)?((ultron|ultron)\s+)?(stop|wait|hold on|enough|shut up|quiet|ruko|bas|chup)\b[\s.!,]*(ultron|ultron|please)?[\s.!]*$/i;
// Separate: \b in JavaScript only knows Latin letters.
const STOP_WORDS_AR = /^\s*(يا\s+)?([أاآإ]و?ل[اأ]?\s?[تط][يو]?ر[اع]?ون[\s،]+)?(توقف|قف|اسكت|كفى|يكفي|خلاص|بس|انتظر)[\s.!،]*([أاآإ]و?ل[اأ]?\s?[تط][يو]?ر[اع]?ون|من فضلك|لو سمحت)?[\s.!،]*$/;
/** Without the optional vowel marks: "توقّف" and "توقف" are the same word. */
const bareArabic = (s: string) => s.replace(/[\u064b-\u0652\u0670\u0640]/g, '');
export const isStop = (said: string): boolean => STOP_WORDS.test(said) || STOP_WORDS_AR.test(bareArabic(said));

/**
 * Heard text that is Ultron's own recent words coming back through a mic.
 * An echo repeats its words in order, so a heard word counts only inside a run
 * of 3+ consecutive words that Ultron also said in a row (first 4 letters is
 * enough: recognizers mishear a little). Echo = 4+ words, 70% of them in such
 * runs. You reusing a few of its words in your own sentence is not an echo.
 * Same rule as the server's is_own_echo.
 */
export function isPastEcho(heard: string, said: string[]): boolean {
  const words = (s: string) => s.toLowerCase().match(WORDS) ?? [];
  const h = words(heard);
  const p = words(said.join(' '));
  if (h.length < 4) return false;
  const same = (a: string, b: string) => a === b || (a.length >= 4 && b.startsWith(a.slice(0, 4)));
  const cut = new Array(h.length).fill(false);
  for (let i = 0; i < h.length; i++) {
    for (let j = 0; j < p.length; j++) {
      let k = 0;
      while (i + k < h.length && j + k < p.length && same(h[i + k], p[j + k])) k++;
      if (k >= 3) for (let n = i; n < i + k; n++) cut[n] = true;
    }
  }
  return cut.filter(Boolean).length >= 0.7 * h.length;
}

/**
 * You talking over Ultron (so it should stop): 3+ real words, under 30% of them
 * words it is saying now. Fewer words, or its own voice misheard, keep it talking;
 * "stop"/"wait" are handled separately. Same rule as the desktop app's is_barge_in.
 */
export function isBargeIn(heard: string, speaking: string): boolean {
  const said = speaking.toLowerCase().match(WORDS) ?? [];
  const long = (heard.toLowerCase().match(WORDS) ?? []).filter((w) => w.length > 3);
  const mine = long.filter((w) => said.some((r) => r === w || r.startsWith(w.slice(0, 4))));
  return long.length >= 3 && mine.length < 0.3 * long.length;
}

/**
 * A reply of 1-2 words ("yes", "stop", "cancel it") is too short to tell whose voice
 * it is: its clip is mostly room noise or Ultron's own last words, which made voice ID
 * reject the owner's "yes" while "I said yes" passed. Counted by the recognized
 * words, not the audio, so background noise can't make it look longer.
 */
export function tooShortToJudge(heard: string): boolean {
  return (heard.match(/[\p{L}\p{N}']+/gu) ?? []).length <= 2;
}
