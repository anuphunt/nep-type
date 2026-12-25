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
// Answered in the speaker's own words, so the check also covers words nobody prepared for.
const own = [
  'आज दिनभरि के गर्नुभयो?',
  'पछिल्लो पटक online के किन्नुभयो?',
  'कुन movie वा series मन पर्‍यो, किन?',
  'Phone वा computer ले के दुःख दिन्छ?',
  'यो weekend को plan के छ?'
];
const clips = (kind, texts) => texts.map((text, i) => ({id:`${kind}-${String(i + 1).padStart(2, '0')}`, kind, text}));
export const lines = [...clips('read', read), ...clips('own', own)];

// Change this date whenever the wording people agree to on the first screen changes.
export const agreement = '2026-12-25';
export const maxSeconds = 30;
