// The sentences people record for the voice typing check (issue 362). The page and the server share this list.
const read = [
  'म office जान्छु',
  'आज meeting कति बजे छ',
  'मेरो phone को battery सकियो',
  'तिमीले email पठायौ कि पठाएनौ',
  'भोलि बिहान दस बजे call गर है',
  'यो project को deadline अर्को हप्ता हो',
  'मलाई एउटा coffee र दुईटा sandwich दिनुस्',
  'password बिर्सिएँ अब reset गर्नुपर्छ',
  'यो file download गरेर laptop मा save गर',
  'आज weekend हो त्यसैले movie हेर्न जाऔँ',
  'मेरो bank account मा पैसा transfer भएन',
  'WiFi को speed एकदम slow छ',
  'Facebook मा photo upload गरेँ',
  'online class बिहान सात बजे सुरु हुन्छ',
  'नेपाल एउटा सुन्दर देश हो',
  'तपाईंलाई कस्तो छ म ठीक छु',
  'आज पानी पर्ला जस्तो छ छाता लिएर जानु',
  'मेरो घर काठमाडौँमा छ',
  'खाना खानुभयो कि छैन',
  'भोलि भेटौँला है'
];
// More of the same: mixed sentences first, then Nepali only.
const extra = [
  'मलाई location पठाऊ म त्यहीँ आउँछु',
  'presentation को slide अझै ready छैन',
  'client ले feedback दिएपछि design change गरौँला',
  'assignment submit गर्ने last date कहिले हो',
  'cash छैन QR बाट payment गर्दा हुन्छ',
  'flight delay भयो airport मै कुर्दै छौँ',
  'traffic jam ले गर्दा ढिलो हुने भयो',
  'आज birthday party छ cake कसले ल्याउँछ',
  'यो link मा click गर्दा error आउँछ',
  'हिजो internet नभएर class join गर्न सकिनँ recording छ भने link पठाइदेऊ न',
  'हिजो राति निकै पानी पर्‍यो',
  'आमाले बनाएको तरकारी एकदम मीठो थियो',
  'पहाडबाट हिमाल छर्लङ्ग देखिन्छ',
  'यो किताब मैले दुई पटक पढिसकेँ',
  'हामी सानो छँदा यो खोलामा पौडी खेल्थ्यौँ अहिले त पानी नै छैन'
];
// Questions the first version asked. No longer shown, but answers already sent stay readable, and
// a page that was open before the change can still finish.
const own = [
  'आज दिनभरि के गर्नुभयो?',
  'पछिल्लो पटक online के किन्नुभयो?',
  'कुन movie वा series मन पर्‍यो, किन?',
  'Phone वा computer ले के दुःख दिन्छ?',
  'यो weekend को plan के छ?'
];
const clips = (kind, texts) => texts.map((text, i) => ({id:`${kind}-${String(i + 1).padStart(2, '0')}`, kind, text}));
export const lines = [...clips('read', read), ...clips('extra', extra)];
export const retired = clips('own', own);

// Change this date whenever the first screen asks people to agree to more than before.
export const agreement = '2026-12-25';
export const maxSeconds = 30;
