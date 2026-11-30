// Writes NepTypeKeyboard/EmojiData.swift. Every entry is checked against the
// Unicode RGI set in Node, and every emoji up to Emoji 15.0 (all that iOS 17.0
// can draw) must be listed. Run: node platforms/ios/generate-emoji.mjs
import { writeFileSync } from 'node:fs';
const chars = s => [...new Intl.Segmenter('en', { granularity: 'grapheme' }).segment(s.replace(/\s+/g, ''))].map(x => x.segment);
const V = '️', J = '‍', rgi = /^\p{RGI_Emoji}$/v;
const fix = e => rgi.test(e) ? e : rgi.test(e + V) ? e + V : e;
const gendered = s => chars(s).flatMap(b => { b = b.replace(V, ''); const j = rgi.test(b) ? b : b + V; return [fix(b), j + J + '♂' + V, j + J + '♀' + V]; });
const roles = ['⚕','🎓','🏫','⚖','🌾','🍳','🔧','🏭','💼','🔬','💻','🎤','🎨','✈','🚀','🚒'].flatMap(r => ['🧑','👨','👩'].map(p => fix(p + J + (rgi.test(r) && !'⚕⚖✈'.includes(r) ? r : r + V))));
const hair = ['👨','👩','🧑'].flatMap(p => ['🦰','🦱','🦳','🦲'].map(h => p + J + h));
const person = (objects) => objects.flatMap(o => ['🧑','👨','👩'].map(p => p + J + o));
const kiss = [['👩','👨'],['👨','👨'],['👩','👩']];
const H = J + '❤' + V + J;
const family = ['👨‍👩‍👦','👨‍👩‍👧','👨‍👩‍👧‍👦','👨‍👩‍👦‍👦','👨‍👩‍👧‍👧','👨‍👨‍👦','👨‍👨‍👧','👨‍👨‍👧‍👦','👨‍👨‍👦‍👦','👨‍👨‍👧‍👧','👩‍👩‍👦','👩‍👩‍👧','👩‍👩‍👧‍👦','👩‍👩‍👦‍👦','👩‍👩‍👧‍👧','👨‍👦','👨‍👦‍👦','👨‍👧','👨‍👧‍👦','👨‍👧‍👧','👩‍👦','👩‍👦‍👦','👩‍👧','👩‍👧‍👦','👩‍👧‍👧'];
const groups = [
['Smileys', 'face.smiling', chars('😀😃😄😁😆😅🤣😂🙂🙃🫠😉😊😇🥰😍🤩😘😗☺😚😙🥲😋😛😜🤪😝🤑🤗🤭🫢🫣🤫🤔🫡🤐🤨😐😑😶🫥😶‍🌫️😏😒🙄😬😮‍💨🤥🫨😌😔😪🤤😴😷🤒🤕🤢🤮🤧🥵🥶🥴😵😵‍💫🤯🤠🥳🥸😎🤓🧐😕🫤😟🙁☹😮😯😲😳🥺🥹😦😧😨😰😥😢😭😱😖😣😞😓😩😫🥱😤😡😠🤬😈👿💀☠💩🤡👹👺👻👽👾🤖😺😸😹😻😼😽🙀😿😾🙈🙉🙊💌💘💝💖💗💓💞💕💟❣💔❤️‍🔥❤️‍🩹❤🩷🧡💛💚💙🩵💜🤎🖤🩶🤍💋💯💢💥💫💦💨🕳💬👁️‍🗨️🗨🗯💭💤')],
['People', 'hand.wave', [...chars('👋🤚🖐✋🖖🫱🫲🫳🫴🫷🫸👌🤌🤏✌🤞🫰🤟🤘🤙👈👉👆🖕👇☝🫵👍👎✊👊🤛🤜👏🙌🫶👐🤲🤝🙏✍💅🤳💪🦾🦿🦵🦶👂🦻👃🧠🫀🫁🦷🦴👀👁👅👄🫦👶🧒👦👧🧑👱👨🧔'), '🧔‍♂️','🧔‍♀️', ...hair, '👩', '👱‍♀️','👱‍♂️', ...chars('🧓👴👵'), ...gendered('🙍🙎🙅🙆💁🙋🧏🙇🤦🤷'), ...roles, ...gendered('👮🕵💂'), '🥷', ...gendered('👷'), ...chars('🫅🤴👸'), ...gendered('👳'), ...chars('👲🧕'), ...gendered('🤵👰'), ...chars('🤰🫃🫄🤱'), '👩‍🍼','👨‍🍼','🧑‍🍼', ...chars('👼🎅🤶'), '🧑‍🎄', ...gendered('🦸🦹🧙🧚🧛🧜🧝🧞🧟'), '🧌', ...gendered('💆💇🚶🧍🧎'), ...person(['🦯','🦼','🦽']), ...gendered('🏃'), ...chars('💃🕺🕴'), ...gendered('👯🧖🧗'), ...chars('🤺🏇⛷🏂'), ...gendered('🏌🏄🚣🏊⛹🏋🚴🚵🤸🤼🤽🤾🤹🧘'), ...chars('🛀🛌'), '🧑‍🤝‍🧑', ...chars('👭👫👬💏'), ...kiss.map(([a,b]) => a+H+'💋'+J+b), '💑', ...kiss.map(([a,b]) => a+H+b), '👪', ...family, ...chars('🗣👤👥🫂👣')]],
['Animals and nature', 'pawprint', chars('🐵🐒🦍🦧🐶🐕🦮🐕‍🦺🐩🐺🦊🦝🐱🐈🐈‍⬛🦁🐯🐅🐆🐴🫎🫏🐎🦄🦓🦌🦬🐮🐂🐃🐄🐷🐖🐗🐽🐏🐑🐐🐪🐫🦙🦒🐘🦣🦏🦛🐭🐁🐀🐹🐰🐇🐿🦫🦔🦇🐻🐻‍❄️🐨🐼🦥🦦🦨🦘🦡🐾🦃🐔🐓🐣🐤🐥🐦🐧🕊🦅🦆🦢🦉🦤🪶🦩🦚🦜🪽🐦‍⬛🪿🐸🐊🐢🦎🐍🐲🐉🦕🦖🐳🐋🐬🦭🐟🐠🐡🦈🐙🐚🪸🪼🐌🦋🐛🐜🐝🪲🐞🦗🪳🕷🕸🦂🦟🪰🪱🦠💐🌸💮🪷🏵🌹🥀🌺🌻🌼🌷🪻🌱🪴🌲🌳🌴🌵🌾🌿☘🍀🍁🍂🍃🪹🪺🍄')],
['Food and drink', 'fork.knife', chars('🍇🍈🍉🍊🍋🍌🍍🥭🍎🍏🍐🍑🍒🍓🫐🥝🍅🫒🥥🥑🍆🥔🥕🌽🌶🫑🥒🥬🥦🧄🧅🥜🫘🌰🫚🫛🍞🥐🥖🫓🥨🥯🥞🧇🧀🍖🍗🥩🥓🍔🍟🍕🌭🥪🌮🌯🫔🥙🧆🥚🍳🥘🍲🫕🥣🥗🍿🧈🧂🥫🍱🍘🍙🍚🍛🍜🍝🍠🍢🍣🍤🍥🥮🍡🥟🥠🥡🦀🦞🦐🦑🦪🍦🍧🍨🍩🍪🎂🍰🧁🥧🍫🍬🍭🍮🍯🍼🥛☕🫖🍵🍶🍾🍷🍸🍹🍺🍻🥂🥃🫗🥤🧋🧃🧉🧊🥢🍽🍴🥄🔪🫙🏺')],
['Activities', 'soccerball', chars('🎃🎄🎆🎇🧨✨🎈🎉🎊🎋🎍🎎🎏🎐🎑🧧🎀🎁🎗🎟🎫🎖🏆🏅🥇🥈🥉⚽⚾🥎🏀🏐🏈🏉🎾🥏🎳🏏🏑🏒🥍🏓🏸🥊🥋🥅⛳⛸🎣🤿🎽🎿🛷🥌🎯🪀🪁🔫🎱🔮🪄🎮🕹🎰🎲🧩🧸🪅🪩🪆♠♥♦♣♟🃏🀄🎴🎭🖼🎨🧵🪡🧶🪢')],
['Travel and places', 'car', chars('🌍🌎🌏🌐🗺🗾🧭🏔⛰🌋🗻🏕🏖🏜🏝🏞🏟🏛🏗🧱🪨🪵🛖🏘🏚🏠🏡🏢🏣🏤🏥🏦🏨🏩🏪🏫🏬🏭🏯🏰💒🗼🗽⛪🕌🛕🕍⛩🕋⛲⛺🌁🌃🏙🌄🌅🌆🌇🌉♨🎠🛝🎡🎢💈🎪🚂🚃🚄🚅🚆🚇🚈🚉🚊🚝🚞🚋🚌🚍🚎🚐🚑🚒🚓🚔🚕🚖🚗🚘🚙🛻🚚🚛🚜🏎🏍🛵🦽🦼🛺🚲🛴🛹🛼🚏🛣🛤🛢⛽🛞🚨🚥🚦🛑🚧⚓🛟⛵🛶🚤🛳⛴🛥🚢✈🛩🛫🛬🪂💺🚁🚟🚠🚡🛰🚀🛸🛎🧳⌛⏳⌚⏰⏱⏲🕰🕛🕧🕐🕜🕑🕝🕒🕞🕓🕟🕔🕠🕕🕡🕖🕢🕗🕣🕘🕤🕙🕥🕚🕦🌑🌒🌓🌔🌕🌖🌗🌘🌙🌚🌛🌜🌡☀🌝🌞🪐⭐🌟🌠🌌☁⛅⛈🌤🌥🌦🌧🌨🌩🌪🌫🌬🌀🌈🌂☂☔⛱⚡❄☃⛄☄🔥💧🌊')],
['Objects', 'lightbulb', chars('👓🕶🥽🥼🦺👔👕👖🧣🧤🧥🧦👗👘🥻🩱🩲🩳👙👚🪭👛👜👝🛍🎒🩴👞👟🥾🥿👠👡🩰👢🪮👑👒🎩🎓🧢🪖⛑📿💄💍💎🔇🔈🔉🔊📢📣📯🔔🔕🎼🎵🎶🎙🎚🎛🎤🎧📻🎷🪗🎸🎹🎺🎻🪕🥁🪘🪇🪈📱📲☎📞📟📠🔋🪫🔌💻🖥🖨⌨🖱🖲💽💾💿📀🧮🎥🎞📽🎬📺📷📸📹📼🔍🔎🕯💡🔦🏮🪔📔📕📖📗📘📙📚📓📒📃📜📄📰🗞📑🔖🏷💰🪙💴💵💶💷💸💳🧾💹✉📧📨📩📤📥📦📫📪📬📭📮🗳✏✒🖋🖊🖌🖍📝💼📁📂🗂📅📆🗒🗓📇📈📉📊📋📌📍📎🖇📏📐✂🗃🗄🗑🔒🔓🔏🔐🔑🗝🔨🪓⛏⚒🛠🗡⚔💣🪃🏹🛡🪚🔧🪛🔩⚙🗜⚖🦯🔗⛓🪝🧰🧲🪜⚗🧪🧫🧬🔬🔭📡💉🩸💊🩹🩼🩺🩻🚪🛗🪞🪟🛏🛋🪑🚽🪠🚿🛁🪤🪒🧴🧷🧹🧺🧻🪣🧼🫧🪥🧽🧯🛒🚬⚰🪦⚱🧿🪬🗿🪧🪪')],
['Symbols', 'heart', chars('🏧🚮🚰♿🚹🚺🚻🚼🚾🛂🛃🛄🛅⚠🚸⛔🚫🚳🚭🚯🚱🚷📵🔞☢☣⬆↗➡↘⬇↙⬅↖↕↔↩↪⤴⤵🔃🔄🔙🔚🔛🔜🔝🛐⚛🕉✡☸☯✝☦☪☮🕎🔯🪯♈♉♊♋♌♍♎♏♐♑♒♓⛎🔀🔁🔂▶⏩⏭⏯◀⏪⏮🔼⏫🔽⏬⏸⏹⏺⏏🎦🔅🔆📶🛜📳📴♀♂⚧⚕✖➕➖➗🟰♾‼⁉❓❔❕❗〰💱💲♻⚜🔱📛🔰⭕✅☑✔❌❎➰➿〽✳✴❇©®™').concat([...'#*0123456789'].map(c => c + V + '⃣'), chars('🔟🔠🔡🔢🔣🔤🅰🆎🅱🆑🆒🆓ℹ🆔Ⓜ🆕🆖🅾🆗🅿🆘🆙🆚🈁🈂🈷🈶🈯🉐🈹🈚🈲🉑🈸🈴🈳㊗㊙🈺🈵🔴🟠🟡🟢🔵🟣🟤⚫⚪🟥🟧🟨🟩🟦🟪🟫⬛⬜◼◻◾◽▪▫🔶🔷🔸🔹🔺🔻💠🔘🔳🔲'))],
];
const flags = [];
for (let a = 0; a < 26; a++) for (let b = 0; b < 26; b++) { const f = String.fromCodePoint(0x1F1E6 + a, 0x1F1E6 + b); if (rgi.test(f) && f !== '🇨🇶') flags.push(f); }
const name = f => new Intl.DisplayNames(['en'], { type: 'region' }).of([...f].map(c => String.fromCharCode(c.codePointAt(0) - 0x1F1E6 + 65)).join(''));
flags.sort((x, y) => name(x).localeCompare(name(y)));
const nations = ['gbeng','gbsct','gbwls'].map(t => '\u{1F3F4}' + [...t].map(c => String.fromCodePoint(0xE0000 + c.charCodeAt(0))).join('') + '\u{E007F}');
groups.push(['Flags', 'flag', ['🇳🇵', ...flags.filter(f => f !== '🇳🇵'), ...nations, ...chars('🏁🚩🎌🏴🏳🏳️‍🌈🏳️‍⚧️🏴‍☠️')]]);

const seen = new Set(), bad = [];
for (const g of groups) { g[2] = g[2].map(fix); for (const e of g[2]) { if (!rgi.test(e)) bad.push(`not RGI: ${e} ${[...e].map(c => c.codePointAt(0).toString(16))}`); if (seen.has(e)) bad.push('duplicate: ' + e); seen.add(e); } }
// Everything after Emoji 15.0 is left out on purpose.
const newer = new Set([...'🫩🫆🪾🫜🪉🪏🫟🫪🫯🫈🫍🫌🛘🪊🪎'].map(c => c.codePointAt(0)));
for (let c = 0x23; c < 0x1FB00; c++) { if (newer.has(c) || (c >= 0x1F9B0 && c <= 0x1F9B3) || (c >= 0x1F1E6 && c <= 0x1F1FF) || (c >= 0x1F3FB && c <= 0x1F3FF)) continue; const s = String.fromCodePoint(c); for (const f of [s, s + V]) if (rgi.test(f) && !seen.has(f) && !seen.has(s)) bad.push('missing: ' + f + ' ' + c.toString(16)); }
if (bad.length) { console.error(bad.join('\n')); process.exit(1); }
// Skin tone: the modifier follows each modifier base. Only kept when the result is RGI.
const base = /\p{Emoji_Modifier_Base}/u;
const tone = (e, t) => [...e].flatMap((c, i, all) => base.test(c) ? [c, t] : c === V && i && base.test(all[i - 1]) ? [] : [c]).join('');
// Toned dancers and wrestlers are newer than iOS 17 can draw.
const toned = [...seen].filter(e => !'👯🤼'.includes([...e][0]) && base.test(e) && ['🏻','🏼','🏽','🏾','🏿'].every(t => rgi.test(tone(e, t))));
const q = s => `"${s}"`;
const line = g => `        EmojiGroup(name: ${q(g[0])}, symbol: ${q(g[1])}, emoji: list(${q(g[2].join(' '))}))`;
writeFileSync(new URL('NepTypeKeyboard/EmojiData.swift', import.meta.url), `// Generated by generate-emoji.mjs. Do not edit.
struct EmojiGroup { let name: String; let symbol: String; let emoji: [String] }

enum EmojiData {
    private static func list(_ text: String) -> [String] { text.split(separator: " ").map(String.init) }
    static let groups: [EmojiGroup] = [
${groups.map(line).join(',\n')}
    ]
    /// Emoji that accept one skin tone.
    static let toneable = Set(list(${q(toned.join(' '))}))
}
`);
console.log(groups.map(g => `${g[0]} ${g[2].length}`).join(', '), 'total', seen.size, 'toneable', toned.length);
