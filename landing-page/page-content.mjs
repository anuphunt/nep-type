import {legalPages} from './legal-pages.mjs';
import {androidAppUrl, iosAppUrl} from './platform.mjs';

export const repository = 'https://github.com/anuphunt/nep-type';
export const homeDescription = 'Type Nepali with English letters and get Nepali Unicode. Free in any browser, with keyboard apps for iPhone, Android, Mac and Windows.';
export const homeTitle = {en: 'Roman to Nepali Typing Online: iPhone, Android, Mac, Windows', ne: 'रोमनबाट नेपाली टाइपिङ अनलाइन: iPhone, Android, Mac, Windows'};
export const homeDescriptions = {en: homeDescription, ne: 'अंग्रेजी अक्षरमा टाइप गरेर नेपाली युनिकोड लेख्नुहोस्। ब्राउजरमा निःशुल्क चल्छ; iPhone, Android, Mac र Windows का किबोर्ड एप पनि छन्।'};

export const nepaliCopy = {
  webLoading: 'टाइपिङ तयार हुँदैछ… अहिले लेख्न सक्नुहुन्छ; तयार भएपछि नेपाली पाठ देखिनेछ।',
  badge: 'नेपाली लेखौँ',
  headline: 'अनलाइन नेपाली लेख्नुहोस्।',
  headlineAccent: 'रोमन अक्षरबाट।',
  description: 'रोमन अक्षरमा नेपाली शब्द लेख्नुहोस्। हिज्जे रोजेर पाठ कपी गर्नुहोस्। ब्राउजरमा निःशुल्क चल्छ।',
  cta: 'Mac का लागि डाउनलोड गर्नुहोस्',
  getApp: 'NepType लिनुहोस्',
  otherPlatforms: 'अन्य प्लेटफर्मका लागि डाउनलोड →',
  downloadNote: 'iPhone, Android, Mac र Windows एप उपलब्ध छन्।',
  windowsCta: 'Windows का लागि डाउनलोड', windowsStatus: 'इन्स्टल गर्ने तरिका',
  offline: 'खुला स्रोत',
  source: 'स्रोत हेर्नुहोस्',
  featuresTitle: 'दैनिक नेपाली लेखाइका लागि।',
  mixedTitle: 'English पनि राख्नुहोस्।',
  mixedDescription: 'दुवै भाषामा लेख्न Nepali + EN रोज्नुहोस्।',
  platformTitle: 'तपाईंको उपकरणका लागि NepType।',
  platformDescription: 'iPhone, Android र Mac एप तथा Windows प्रिभ्यु उपलब्ध छन्।',
  privacyTitle: 'लेखाइ उपकरणमै रहन्छ।',
  privacyDescription: 'प्याड खोल्न इन्टरनेट चाहिन्छ। लोड भएपछि लेखाइ उपकरणमै प्रशोधन हुन्छ।',
  choiceTitle: 'सही शब्द रोज्नुहोस्।',
  choiceDescription: 'हिज्जे रोज्नुहोस् वा मूल शब्द राख्नुहोस्।',
  flowTitle: 'जहाँ चाहिन्छ, पेस्ट गर्नुहोस्।',
  flowDescription: 'नेपाली पाठ कपी गरेर आफ्नो एपमा लैजानुहोस्।',
  footerTagline: 'नेपाली लेख्ने प्याड।',
  tryLink: 'नेपाली टाइप गर्नुहोस्', tryTitle: 'रोमनबाट नेपाली टाइपिङ प्याड।', tryDescription: 'namaste लेख्दा नमस्ते आउँछ। पाठ यही उपकरणमा प्रशोधन हुन्छ। खाता चाहिँदैन।',
  webShortcutHelp: 'शब्द छानेर चाहिएको सुझाव थिच्नुहोस्। कम्प्युटरमा Option/Alt र सुझावको नम्बर थिच्न सक्नुहुन्छ।',
  webModeLabel: 'लेखाइको मोड', webExample: 'उदाहरण हेर्नुहोस्', webInputLabel: 'रोमन लेखाइ', webOutputLabel: 'नेपाली लेखाइ', webClear: 'खाली गर्नुहोस्', webSuggestions: 'अर्को हिज्जे हेर्न शब्द छान्नुहोस्।', webLocal: 'उपकरणमै प्रशोधन', webReady: 'रिपोर्ट नपठाएसम्म तपाईंको लेखाइ यही ब्राउजरमा रहन्छ।', webReport: 'शब्द मिलेन?'
};

export const labels = {
  Downloads: 'डाउनलोड', Articles: 'लेखहरू', 'Typing guide': 'टाइपिङ सिक्नुहोस्', Features: 'सुविधाहरू', FAQ: 'प्रश्नहरू', 'Report a wrong word': 'नमिलेको शब्द पठाउनुहोस्', Changelog: 'परिवर्तनहरू',
  'Get NepType': 'NepType लिनुहोस्', Home: 'गृहपृष्ठ', Platforms: 'प्लेटफर्महरू',
  Support: 'सहयोग', Feedback: 'प्रतिक्रिया', 'Privacy Policy': 'गोपनीयता नीति', 'Terms of Service': 'सेवाका सर्तहरू', Project: 'परियोजना',
  'About NepType': 'NepType बारे', 'Open source': 'खुला स्रोत', 'In progress': 'काम हुँदैछ',
  'Local processing': 'उपकरणमै प्रशोधन', 'Coming soon': 'छिट्टै आउँदैछ', 'Available now': 'उपलब्ध छ',
  'Try it': 'प्रयोग गर्नुहोस्',
  'Works offline': 'अफलाइन चल्छ', 'YOU TYPE': 'तपाईंको लेखाइ', NEPTYPE: 'NEPTYPE',
  'ON YOUR DEVICE': 'तपाईंकै उपकरणमा', 'No connection needed': 'इन्टरनेट चाहिँदैन',
  'Try another spelling': 'अर्को हिज्जे रोज्नुहोस्', 'Copy example': 'उदाहरण कपी गर्नुहोस्',
  MESSAGE: 'सन्देश', 'Got it': 'ठीक छ'
};

export const pages = {
  faq: {
    en: {
      title: 'Nepali Typing FAQ | NepType', heading: 'Nepali typing questions, answered.',
      description: 'Answers about online Nepali typing, Roman-to-Nepali conversion, spelling suggestions, browser privacy, and the offline Mac app and Windows preview.',
      sections: [
        ['How does NepType work?', 'Type Roman letters in the pad. NepType suggests Nepali spellings, then you copy the result.'],
        ['Can I keep English words?', 'Yes. Nepali + EN keeps recognized English words. You can also choose the original spelling.'],
        ['Does it work offline?', 'The Mac app and Windows preview work offline. The browser tool needs a connection to open and load its dictionary; typing then runs locally. Reloading needs a connection. The typing pads do not need an account.', {links: [['Check what the browser pad does when the connection drops', '/articles/nepali-typing-browser-offline-check/']]}],
        ['Is English to Nepali typing the same as translation?', 'No. NepType changes Romanized Nepali into Devanagari: namaste becomes नमस्ते. It does not translate the meaning of English sentences.'],
        ['Is the output Nepali Unicode?', 'Yes. Copy the Unicode Nepali text into a message or document. NepType does not convert legacy Preeti documents.'],
        ['Can I use the tool on a phone?', 'Yes. NepType is on the App Store for iPhone and on Google Play for Android, and the browser typing pad works on any phone or computer.'],
        ['Will my draft be saved?', 'No. Copy text you want to keep before closing or reloading the page.'],
        ['Can I type directly in other apps?', 'The Mac pad lets you copy and paste text. The Mac app also includes an optional system keyboard for typing directly in other apps. Open Keyboard setup in NepType to install it, then add it in macOS Keyboard settings. Installing the pad does not activate the keyboard. Compatibility across apps is still being tested.', {links: [['Mac keyboard setup', '/mac/']]}],
        ['What if a word is wrong?', 'Select another spelling from the suggestions, or keep your original word. Names and ambiguous words may need a correction.']
      ]
    },
    ne: {
      title: 'नेपाली टाइपिङका प्रश्नहरू | NepType', heading: 'नेपाली टाइपिङका प्रश्न र उत्तर।',
      description: 'NepType मा रोमनबाट नेपाली लेख्ने, अंग्रेजी शब्द राख्ने र अफलाइन प्रयोग गर्नेबारे जानकारी।',
      sections: [
        ['NepType कसरी चल्छ?', 'प्याडमा रोमन अक्षर टाइप गर्नुहोस्। NepType ले नेपाली हिज्जे सुझाउँछ। तयार भएको पाठ कपी गर्नुहोस्।'],
        ['अंग्रेजी शब्द राख्न मिल्छ?', 'मिल्छ। Nepali + EN ले चिनेका अंग्रेजी शब्द राख्छ। तपाईं मूल हिज्जे पनि रोज्न सक्नुहुन्छ।'],
        ['अफलाइन चल्छ?', 'Mac एप र Windows प्रिभ्यु अफलाइन चल्छन्। ब्राउजरको प्याड खोल्न र शब्दकोश लोड गर्न इन्टरनेट चाहिन्छ। त्यसपछि टाइपिङ उपकरणमै हुन्छ। पृष्ठ फेरि खोल्दा इन्टरनेट चाहिन्छ। खाता चाहिँदैन।', {links: [['इन्टरनेट छुट्दा ब्राउजर प्याडमा के हुन्छ, जाँच्नुहोस्', '/articles/nepali-typing-browser-offline-check/']]}],
        ['अंग्रेजीबाट नेपाली टाइपिङ भनेको अनुवाद हो?', 'होइन। NepType ले रोमनमा लेखेका नेपाली शब्दलाई देवनागरीमा बदल्छ। जस्तै, namaste बाट नमस्ते बन्छ। अंग्रेजी वाक्यको अर्थ अनुवाद गर्दैन।'],
        ['तयार पाठ नेपाली युनिकोड हो?', 'हो। तयार युनिकोड पाठ सन्देश वा कागजातमा कपी गर्न सकिन्छ। NepType ले पुराना प्रीति कागजात रूपान्तरण गर्दैन।'],
        ['फोनमा प्रयोग गर्न मिल्छ?', 'मिल्छ। NepType iPhone का लागि App Store मा र Android का लागि Google Play मा उपलब्ध छ। फोन वा कम्प्युटरको ब्राउजरमा टाइपिङ प्याड पनि प्रयोग गर्न मिल्छ।'],
        ['लेखेको पाठ सुरक्षित रहन्छ?', 'पृष्ठ बन्द गर्दा वा फेरि लोड गर्दा पाठ हराउँछ। राख्नुपर्ने पाठ पहिले कपी गर्नुहोस्।'],
        ['अरू एपमा सिधै टाइप गर्न मिल्छ?', 'Mac प्याडमा लेखेको पाठ कपी गरेर अन्य एपमा पेस्ट गर्न मिल्छ। अरू एपमा सिधै टाइप गर्न वैकल्पिक Mac सिस्टम किबोर्ड पनि समावेश छ। NepType को Keyboard setup बाट इन्स्टल गरेपछि macOS Keyboard settings मा थप्नुहोस्। प्याड इन्स्टल गर्दा किबोर्ड आफैँ सक्रिय हुँदैन। विभिन्न एपसँगको अनुकूलता अझै जाँचिँदैछ।', {links: [['Mac किबोर्ड सेटअप', '/mac/']]}],
        ['शब्द गलत भए के गर्ने?', 'सुझावबाट अर्को हिज्जे रोज्नुहोस् वा मूल शब्द राख्नुहोस्। नाम र अस्पष्ट शब्द सच्याउनुपर्ने हुन सक्छ।']
      ]
    }
  },
  iphone: {
    en: {
      title: 'Nepali Keyboard for iPhone | NepType', heading: 'Type Nepali on iPhone.',
      description: 'Install NepType, a free Nepali keyboard for iPhone. Add it in Keyboard settings, then type Roman letters and get Nepali.',
      image: {src: '/assets/neptype-iphone.png', width: 1320, height: 759, alt: 'NepType Nepali keyboard on iPhone suggesting नमस्ते for namaste'},
      sections: [
        ['Install NepType', 'Download NepType from the App Store. Then open Settings > General > Keyboard > Keyboards > Add New Keyboard and choose NepType.', {steps: ['Download NepType from the App Store.', 'Open Settings > General > Keyboard > Keyboards > Add New Keyboard and choose NepType.', 'Open any text field, tap the keyboard switcher and choose NepType.'], links: [['Get NepType on the App Store', iosAppUrl]]}],
        ['Write in Nepali', 'Type Roman letters and tap the Nepali spelling you mean. Nepali + EN keeps recognized English words, and All Nepali writes in Nepali letters.'],
        ['Works on your phone', 'NepType is free for iPhone on iOS 17 or later. The keyboard works on the device and sends no typed text.']
      ], link: 'Get NepType on the App Store'
    },
    ne: {
      title: 'iPhone मा नेपाली किबोर्ड | NepType', heading: 'iPhone मा नेपाली टाइप गर्नुहोस्।',
      description: 'NepType निःशुल्क नेपाली किबोर्ड iPhone मा इन्स्टल गर्नुहोस्, Keyboard settings मा थप्नुहोस् र रोमन अक्षरबाट नेपाली लेख्नुहोस्।',
      image: {src: '/assets/neptype-iphone.png', width: 1320, height: 759, alt: 'iPhone मा NepType नेपाली किबोर्डले namaste का लागि नमस्ते सुझाउँदै'},
      sections: [
        ['NepType इन्स्टल गर्नुहोस्', 'App Store बाट NepType डाउनलोड गर्नुहोस्। त्यसपछि Settings > General > Keyboard > Keyboards > Add New Keyboard खोलेर NepType रोज्नुहोस्।', {steps: ['App Store बाट NepType डाउनलोड गर्नुहोस्।', 'Settings > General > Keyboard > Keyboards > Add New Keyboard खोलेर NepType रोज्नुहोस्।', 'कुनै पाठ फाँट खोलेर किबोर्ड बदल्ने बटन थिच्नुहोस् र NepType रोज्नुहोस्।'], links: [['App Store मा NepType हेर्नुहोस्', iosAppUrl]]}],
        ['नेपालीमा लेख्नुहोस्', 'रोमन अक्षर टाइप गरेर चाहेको नेपाली हिज्जे थिच्नुहोस्। Nepali + EN ले चिनेका अंग्रेजी शब्द राख्छ, र All Nepali ले नेपाली अक्षरमै लेख्छ।'],
        ['फोनमै चल्छ', 'NepType iPhone मा iOS 17 वा पछिल्लो संस्करणका लागि निःशुल्क छ। किबोर्ड उपकरणमै चल्छ र लेखेको पाठ कतै पठाउँदैन।']
      ], link: 'App Store मा NepType हेर्नुहोस्'
    }
  },
  android: {
    en: {
      title: 'Nepali Keyboard for Android | NepType', heading: 'Type Nepali on Android.',
      description: 'Install NepType, a free Nepali keyboard for Android. Turn it on in keyboard settings, then type Roman letters and get Nepali.',
      image: {src: '/assets/neptype-android.png', width: 1080, height: 2400, alt: 'NepType Nepali keyboard on Android with the number row and Nepali + EN mode'},
      sections: [
        ['Install NepType', 'Download NepType from Google Play. Then open Settings > System > Languages & input > On-screen keyboard > Manage on-screen keyboards and turn on NepType.', {steps: ['Download NepType from Google Play.', 'Open Settings > System > Languages & input > On-screen keyboard > Manage on-screen keyboards and turn on NepType.', 'Open any text field, tap the keyboard switcher and choose NepType.'], links: [['Get it on Google Play', androidAppUrl]]}],
        ['Write in Nepali', 'Type Roman letters and tap the Nepali spelling you mean. Nepali + EN keeps recognized English words, and All Nepali writes in Nepali letters.'],
        ['Works on your phone', 'NepType is free for Android on Android 9 or later. The keyboard works on the device and sends no typed text.']
      ], link: 'Get it on Google Play'
    },
    ne: {
      title: 'Android मा नेपाली किबोर्ड | NepType', heading: 'Android मा नेपाली टाइप गर्नुहोस्।',
      description: 'NepType निःशुल्क नेपाली किबोर्ड Android मा इन्स्टल गर्नुहोस्, किबोर्ड सेटिङमा सक्रिय गर्नुहोस् र रोमन अक्षरबाट नेपाली लेख्नुहोस्।',
      image: {src: '/assets/neptype-android.png', width: 1080, height: 2400, alt: 'Android मा NepType नेपाली किबोर्ड, number row र Nepali + EN मोडसहित'},
      sections: [
        ['NepType इन्स्टल गर्नुहोस्', 'Google Play बाट NepType डाउनलोड गर्नुहोस्। त्यसपछि Settings > System > Languages & input > On-screen keyboard > Manage on-screen keyboards खोलेर NepType सक्रिय गर्नुहोस्।', {steps: ['Google Play बाट NepType डाउनलोड गर्नुहोस्।', 'Settings > System > Languages & input > On-screen keyboard > Manage on-screen keyboards खोलेर NepType सक्रिय गर्नुहोस्।', 'कुनै पाठ फाँट खोलेर किबोर्ड बदल्ने बटन थिच्नुहोस् र NepType रोज्नुहोस्।'], links: [['Google Play मा NepType हेर्नुहोस्', androidAppUrl]]}],
        ['नेपालीमा लेख्नुहोस्', 'रोमन अक्षर टाइप गरेर चाहेको नेपाली हिज्जे थिच्नुहोस्। Nepali + EN ले चिनेका अंग्रेजी शब्द राख्छ, र All Nepali ले नेपाली अक्षरमै लेख्छ।'],
        ['फोनमै चल्छ', 'NepType Android 9 वा पछिल्लो संस्करणका लागि निःशुल्क छ। किबोर्ड उपकरणमै चल्छ र लेखेको पाठ कतै पठाउँदैन।']
      ], link: 'Google Play मा NepType हेर्नुहोस्'
    }
  },
  mac: {
    en: {
      title: 'Nepali Typing for Mac — Offline Typing Pad | NepType', heading: 'Type Nepali offline on Mac.',
      description: 'Download NepType for Mac. Drag the app into Applications and type Nepali offline on macOS 13 or later, on Apple silicon or Intel.',
      sections: [
        ['Install NepType', 'The download supports Apple silicon and Intel Macs running macOS 13 or later. Open the .dmg file, drag NepType onto the Applications shortcut, then open NepType from your Applications folder.', {steps: ['Download and open the NepType .dmg file.', 'Drag NepType to Applications.', 'Open NepType from Applications, then eject the disk image.']}],
        ['Write in Nepali', 'Type namaste in the Roman input field to get नमस्ते. Use Nepali + EN to keep recognized English words, or choose All Nepali.'],
        ['Use your text', 'Choose a visible spelling with Command+1–5, then copy or share the output. The pad works offline and restores your last draft when opened. Clear removes the draft text. Selected spellings are remembered locally. Keep a separate copy of text you want to retain.'],
        ['Typing pad or system keyboard?', 'The Mac pad uses copy and paste. An optional experimental system input source is bundled: open Keyboard setup in the app to install it, then add it in macOS Keyboard settings. Installing the pad does not enable it. In the keyboard, Option-Z turns English on and off, and Option-Shift-Z switches between Nepali + EN and All Nepali; the input menu lists both. English stays on only in the app where you turned it on. Compatibility with other apps is still being tested.'],
        ['Build from source', 'Developers can also build the app from its open-source repository. Building requires Apple’s Xcode command-line tools.', {links: [['Source and build instructions', 'https://github.com/anuphunt/nep-type']]}]
      ], link: 'Get NepType on GitHub'
    },
    ne: {
      title: 'Mac मा नेपाली टाइपिङ | NepType लिनुहोस्', heading: 'Mac का लागि NepType।',
      description: 'Mac का लागि NepType डाउनलोड गर्नुहोस् र Applications मा सार्नुहोस्। macOS 13 वा पछिल्लो संस्करणका Apple silicon र Intel Mac मा अफलाइन नेपाली लेख्नुहोस्।',
      sections: [
        ['NepType इन्स्टल गर्नुहोस्', 'यो डाउनलोड macOS 13 वा पछिल्लो संस्करण चल्ने Apple silicon र Intel Mac का लागि हो। .dmg फाइल खोल्नुहोस्, NepType लाई Applications सर्टकटमा तानेर सार्नुहोस् र Applications फोल्डरबाट एप खोल्नुहोस्।', {steps: ['NepType को .dmg फाइल डाउनलोड गरेर खोल्नुहोस्।', 'NepType लाई Applications मा तानेर सार्नुहोस्।', 'Applications बाट NepType खोल्नुहोस् र डिस्क इमेज इजेक्ट गर्नुहोस्।']}],
        ['नेपालीमा लेख्नुहोस्', 'रोमन इनपुटमा namaste लेख्दा नमस्ते आउँछ। चिनेका अंग्रेजी शब्द राख्न Nepali + EN वा नेपाली अक्षरका लागि All Nepali रोज्नुहोस्।'],
        ['पाठ प्रयोग गर्नुहोस्', 'Command+1–5 बाट देखिएको हिज्जे रोजेर तयार पाठ कपी वा सेयर गर्नुहोस्। प्याड अफलाइन चल्छ। फेरि खोल्दा अघिल्लो मस्यौदा पुनः खुल्छ। Clear ले मस्यौदाको पाठ हटाउँछ। रोजेका हिज्जे स्थानीय रूपमा सम्झिन्छ। राख्नुपर्ने पाठको छुट्टै प्रतिलिपि राख्नुहोस्।'],
        ['प्याड वा सिस्टम किबोर्ड?', 'Mac प्याडबाट पाठ कपी गरेर अन्य एपमा पेस्ट गर्न मिल्छ। वैकल्पिक सिस्टम इनपुट स्रोत पनि समावेश छ र परीक्षणको चरणमा छ। एपको Keyboard setup बाट इन्स्टल गरेपछि macOS Keyboard settings मा थप्नुपर्छ। प्याड इन्स्टल गर्दा यो आफैँ सक्रिय हुँदैन। किबोर्डमा Option-Z ले English खोल्छ र बन्द गर्छ, Option-Shift-Z ले Nepali + EN र All Nepali बीच फेर्छ। इनपुट मेनुमा दुवै देखिन्छन्। English जुन एपमा खोल्नुभयो, त्यही एपमा मात्र रहन्छ। अन्य एपसँगको अनुकूलता परीक्षण हुँदैछ।'],
        ['स्रोतबाट बिल्ड गर्ने तरिका', 'डेभलपरले खुला स्रोत रिपोजिटरीबाट पनि एप बिल्ड गर्न सक्छन्। त्यसका लागि Apple का Xcode command-line tools चाहिन्छ।', {links: [['स्रोत र बिल्ड गर्ने निर्देशन', 'https://github.com/anuphunt/nep-type']]}]
      ], link: 'GitHub मा NepType लिनुहोस्'
    }
  },
  about: {
    en: {title: 'About NepType | Open-Source Nepali Typing', heading: 'About NepType.', description: 'NepType is an open-source Nepali typing project by Anup Dhakal and contributors, with a browser pad, Mac app and Windows preview.', sections: [['', 'NepType is an open-source Nepali typing project built by Anup Dhakal and contributors. It offers a browser pad, an offline Mac app and an offline Windows preview. It uses local dictionaries and phonetic rules to turn Roman letters into Nepali.'], ['', 'On the public Nepalipi transliteration benchmark (December 2026), NepType’s first suggestion matched the reference for 63.17% of words in All Nepali mode. NepType was developed against those public test sets, so this is a regression check, not a blind test.', {links: [['Benchmark details on What’s New', '/changelog/']]}], ['', 'The project’s original code is available under the MIT license. Third-party data has separate terms documented in the repository.']], link: 'View the project'},
    ne: {title: 'NepType बारे | खुला स्रोत नेपाली टाइपिङ', heading: 'NepType बारे।', description: 'अनुप ढकाल र योगदानकर्ताहरूले बनाएको खुला स्रोत नेपाली टाइपिङ उपकरण। ब्राउजर प्याड, अफलाइन Mac एप र Windows प्रिभ्यु उपलब्ध छन्।', sections: [['', 'NepType अनुप ढकाल र योगदानकर्ताहरूले बनाएको खुला स्रोत नेपाली टाइपिङ उपकरण हो। ब्राउजर प्याड, अफलाइन Mac एप र Windows प्रिभ्यु उपलब्ध छन्। यसले स्थानीय शब्दकोश र ध्वनिसम्बन्धी नियमबाट रोमन अक्षरलाई नेपालीमा बदल्छ।'], ['', 'Nepalipi को सार्वजनिक लिप्यन्तरण बेन्चमार्क (डिसेम्बर २०२६) मा All Nepali मोडमा NepType को पहिलो सुझाव 63.17% शब्दमा सन्दर्भसँग मिल्यो। NepType यिनै सार्वजनिक परीक्षण सेटसँग जाँच्दै विकास गरिएको हो, त्यसैले यो नयाँ परीक्षा नभई सुधार नबिग्रेको जाँच हो।', {links: [['नयाँ परिवर्तनमा बेन्चमार्कको विवरण', '/changelog/']]}], ['', 'परियोजनाको मूल कोड MIT लाइसेन्समा उपलब्ध छ। बाह्य डेटाका छुट्टै सर्तहरू रिपोजिटरीमा छन्।']], link: 'परियोजना हेर्नुहोस्'}
  },
  report: {
    en: {kind: 'report', title: 'Report a Wrong Word | NepType', heading: 'Wrong word?', description: 'Tell NepType about a Nepali word it got wrong, or another problem with the typing pad, keyboard or apps. No account needed.', sections: []},
    ne: {kind: 'report', title: 'नमिलेको शब्द पठाउनुहोस् | NepType', heading: 'शब्द मिलेन?', description: 'NepType ले नमिलाएको नेपाली शब्द वा टाइपिङ प्याड, किबोर्ड र एपको अन्य समस्या पठाउनुहोस्। खाता चाहिँदैन।', sections: []}
  },
  changelog: {
    en: {title: 'What’s New | NepType', heading: 'What’s new.', description: 'NepType updates: Mac 0.1.11 and Windows 0.1.8-preview.1 show letters at once and fix more words, Windows gets the Mac’s mode shortcuts and works in 32-bit apps, Mac 0.1.10 and Windows 0.1.7-preview.1 bring faster typing, English words kept in Nepali + EN and wrong-word reports, Mac 0.1.9 and Windows 0.1.6-preview.1 make keyboard setup more reliable, Mac 0.1.8 and Windows 0.1.5-preview.1 bring more accurate words and in-app updates, and a public benchmark result.', sections: [['December 2026: Mac 0.1.11 and Windows 0.1.8-preview.1', 'Letters now appear the moment you type them, and the word converts in the background, so typing never waits. More words come out right: first-person verbs agree with the subject (maile bhat pakaye gives पकाएँ), more chat verb forms are read (gauxa gives गाउँछ, khayena gives खाएन), momo gives मःमः and sadhain gives सधैँ. On Mac, the suggestion row starts with the letters you typed, and the note after a mode switch names the shortcut back. On Windows, modes switch the same way as on the Mac: Ctrl+Shift+Space turns English on and off, and Ctrl+Shift+Alt+Space switches between Nepali + EN and All Nepali. English stays on only in the app where you turned it on. The Windows keyboard now also works in 32-bit apps, including 32-bit Word. Both apps update themselves within a day.', {links: [['Mac download and setup', '/mac/'], ['Windows preview and setup', '/windows/']]}], ['December 2026: Mac 0.1.10 and Windows 0.1.7-preview.1', 'Both releases share a faster engine: each key is handled up to 16 times quicker, with the same suggestions. Nepali + EN now keeps everyday English words, app names and brands in English, and All Nepali writes numbers as ०–९ (you can turn this off). If you fix a letter inside a word, the whole word converts again. You can also report a wrong word from the menu. On Mac, Return keeps the Nepali word, including Command-Return to send. On Windows, setup explains which versions of Word the keyboard works in. Both apps update themselves within a day.', {links: [['Mac download and setup', '/mac/'], ['Windows preview and setup', '/windows/']]}], ['December 2026: Mac 0.1.9 and Windows 0.1.6-preview.1', 'Both releases make the system keyboard easier to set up. On Mac, Install Keyboard no longer asks you to sign out when macOS is just slow to add the keyboard. It tells you to look for NepType Nepali in the input menu, and Keyboard Settings now uses the same name. On Windows, setup adds NepType Nepali Keyboard to your keyboard list, so it shows up when you press Windows+Space. If you already installed NepType, open the typing pad and click Keyboard setup to add it. Your default keyboard stays the same.', {links: [['Mac download and setup', '/mac/'], ['Windows preview and setup', '/windows/']]}], ['December 2026: Mac 0.1.8 and Windows 0.1.5-preview.1', 'Mac 0.1.8 and Windows 0.1.5-preview.1 share an updated engine. We typed 200,000 words from Nepali Wikipedia in Roman letters and fixed the words NepType got wrong: in All Nepali mode the first suggestion is now right for 92.6% of them, up from 90.3%. Past-tense verbs agree with the subject (म ... गएँ, हामी ... गयौँ), chat forms such as jaula become जाउँला, and chat spellings such as pardaxa and thyo are read as the word meant. Mac 0.1.8 is the first version that updates itself: it checks for a new version once a day. On Windows, the typing pad can now update itself too, and it starts with Windows in the notification area so the system keyboard also gets updates.', {links: [['Mac download and setup', '/mac/'], ['Windows preview and setup', '/windows/']]}], ['December 2026: Windows keyboard preview', 'Windows 0.1.4-preview.1 is the first Windows release with a system keyboard. Press Win+Space, choose NepType Nepali Keyboard and type Roman Nepali directly in other apps. The typing pad is still included. It is an unsigned preview: it has passed automated tests, but has not yet been checked by hand in Office, browsers and other apps on Windows 10 or 11.', {links: [['Windows preview and setup', '/windows/']]}], ['December 2026: Mac 0.1.7 and more accurate suggestions', 'Mac 0.1.7, the Windows preview and the browser pad share an updated engine. A trusted Nepali word list ranks suggestions, unfamiliar words offer several spellings, ma and pani follow the words around them (म or मा, पनि or पानी), and endings joined to a word, as in sansthanharuko, are read correctly. On Mac, Keyboard setup → Install Keyboard adds the system keyboard and switches to it in one step.', {links: [['Mac download and setup', '/mac/']]}], ['December 2026: public benchmark result', 'On the public Nepalipi transliteration benchmark (v1.1.0, word set, first suggestion), published on December 7, 2026, NepType scored 63.17% in All Nepali mode and 55.89% in Nepali + EN mode. The same page lists Nepalipi at 54.08% and Google Input Tools at 34.31%. NepType was developed and checked against these public test sets, so read the result as a regression check, not a blind test.', {links: [['Nepalipi benchmark results', 'https://nepalipi.github.io/benchmark'], ['How NepType was run', 'https://github.com/anuphunt/nep-type/tree/main/evaluation/nepalipi/benchmark-v1.1.0']]}], ['Other platforms', 'The iPhone app is available on the App Store, and the Android app is now on Google Play. A Linux app is coming soon. You can use the browser typing pad on Linux until then.', {links: [['All platforms', '/download/']]}]], link: 'Follow development on GitHub'},
    ne: {title: 'नयाँ परिवर्तनहरू | NepType', heading: 'नयाँ परिवर्तनहरू।', description: 'NepType का नयाँ परिवर्तन: Mac 0.1.11 र Windows 0.1.8-preview.1 मा अक्षर तुरुन्तै देखिन्छन् र अझ धेरै शब्द सच्याइएका छन्, Windows मा Mac जस्तै मोड बदल्ने सर्टकट र 32-bit एपमा पनि चल्ने किबोर्ड, Mac 0.1.10 र Windows 0.1.7-preview.1 मा अझ छिटो टाइपिङ, Nepali + EN मा अङ्ग्रेजी शब्द जस्ताको तस्तै र गलत शब्द रिपोर्ट गर्ने सुविधा, Mac 0.1.9 र Windows 0.1.6-preview.1 ले किबोर्ड सेटअप अझ भरपर्दो बनाउँछन्, Mac 0.1.8 र Windows 0.1.5-preview.1 मा अझ सही शब्द र एपभित्रै अपडेट, र सार्वजनिक बेन्चमार्कको नतिजा।', sections: [['डिसेम्बर २०२६: Mac 0.1.11 र Windows 0.1.8-preview.1', 'अब टाइप गर्नेबित्तिकै अक्षर देखिन्छन्, र शब्द पछाडि बदलिँदै जान्छ, त्यसैले टाइपिङ कहिल्यै रोकिँदैन। अझ धेरै शब्द सही आउँछन्: प्रथम पुरुषका क्रियापद कर्तासँग मिल्छन् (maile bhat pakaye ले पकाएँ दिन्छ), च्याटमा लेखिने थप क्रियाका रूप पढिन्छन् (gauxa ले गाउँछ, khayena ले खाएन), momo ले मःमः र sadhain ले सधैँ दिन्छ। Mac मा सुझावको पङ्क्ति तपाईंले टाइप गरेका अक्षरबाट सुरु हुन्छ, र मोड बदलेपछि आउने सूचनाले फर्किने सर्टकट बताउँछ। Windows मा मोड Mac जस्तै बदलिन्छ: Ctrl+Shift+Space ले English खोल्छ र बन्द गर्छ, Ctrl+Shift+Alt+Space ले Nepali + EN र All Nepali बीच फेर्छ। English जुन एपमा खोल्नुभयो, त्यही एपमा मात्र रहन्छ। Windows किबोर्ड अब 32-bit एपमा पनि चल्छ, 32-bit Word मा समेत। दुवै एप एक दिनभित्र आफैं अपडेट हुन्छन्।', {links: [['Mac डाउनलोड र सेटअप', '/mac/'], ['Windows प्रिभ्यु र सेटअप', '/windows/']]}], ['डिसेम्बर २०२६: Mac 0.1.10 र Windows 0.1.7-preview.1', 'यी दुवै संस्करणमा अझ छिटो इन्जिन छ: हरेक अक्षर टाइप गर्दा अब 16 गुणासम्म छिटो चल्छ, सुझाव उस्तै रहन्छन्। Nepali + EN मोडले दैनिक प्रयोग हुने अङ्ग्रेजी शब्द, एपका नाम र ब्रान्डलाई अङ्ग्रेजीमै राख्छ, र All Nepali मोडले अङ्कलाई ०–९ मा लेख्छ (यो बन्द गर्न मिल्छ)। शब्दभित्रको एउटा अक्षर सच्याउँदा पूरै शब्द फेरि बदलिन्छ। गलत शब्द आएमा मेनुबाटै रिपोर्ट गर्न सकिन्छ। Mac मा Return थिच्दा नेपाली शब्द जस्ताको तस्तै रहन्छ, Command-Return ले पठाउँदा पनि। Windows मा सेटअपले किबोर्ड Word को कुन संस्करणमा चल्छ भनेर बताउँछ। दुवै एप एक दिनभित्र आफैं अपडेट हुन्छन्।', {links: [['Mac डाउनलोड र सेटअप', '/mac/'], ['Windows प्रिभ्यु र सेटअप', '/windows/']]}], ['डिसेम्बर २०२६: Mac 0.1.9 र Windows 0.1.6-preview.1', 'यी दुवै संस्करणले सिस्टम किबोर्ड सेटअप सजिलो बनाउँछन्। Mac मा macOS ले किबोर्ड थप्न ढिलो गर्दा Install Keyboard ले अब साइन आउट गर्न भन्दैन। बरु मेनु बारको इनपुट मेनुमा NepType Nepali हेर्न भन्छ, र Keyboard Settings मा पनि अब यही नाम देखिन्छ। Windows मा सेटअपले NepType Nepali Keyboard लाई तपाईंको किबोर्ड सूचीमा थप्छ, त्यसैले Windows+Space थिच्दा यो देखिन्छ। पहिले नै NepType इन्स्टल गर्नुभएको छ भने टाइपिङ प्याड खोलेर Keyboard setup थिच्नुहोस्। तपाईंको मुख्य किबोर्ड जस्ताको तस्तै रहन्छ।', {links: [['Mac डाउनलोड र सेटअप', '/mac/'], ['Windows प्रिभ्यु र सेटअप', '/windows/']]}], ['डिसेम्बर २०२६: Mac 0.1.8 र Windows 0.1.5-preview.1', 'Mac 0.1.8 र Windows 0.1.5-preview.1 ले अद्यावधिक इन्जिन प्रयोग गर्छन्। नेपाली विकिपिडियाका 200,000 शब्द रोमन अक्षरमा टाइप गरेर NepType ले गलत लेखेका शब्दहरू सच्याइयो: All Nepali मोडमा पहिलो सुझाव अब 92.6% शब्दमा सही छ, पहिले 90.3% थियो। भूतकालका क्रियापद कर्तासँग मिल्छन् (म ... गएँ, हामी ... गयौँ), jaula जस्ता च्याटका रूप जाउँला बन्छन्, र pardaxa, thyo जस्ता च्याटका हिज्जे भन्न खोजेकै शब्दका रूपमा पढिन्छन्। Mac 0.1.8 आफैं अपडेट हुने पहिलो संस्करण हो: यसले दिनको एक पटक नयाँ संस्करण जाँच्छ। Windows मा टाइपिङ प्याड पनि अब आफैं अपडेट हुन्छ, र सिस्टम किबोर्डले पनि अपडेट पाओस् भनेर Windows सुरु हुँदा नोटिफिकेसन एरियामा खुल्छ।', {links: [['Mac डाउनलोड र सेटअप', '/mac/'], ['Windows प्रिभ्यु र सेटअप', '/windows/']]}], ['डिसेम्बर २०२६: Windows किबोर्ड प्रिभ्यु', 'Windows 0.1.4-preview.1 सिस्टम किबोर्ड भएको पहिलो Windows संस्करण हो। Win+Space थिचेर NepType Nepali Keyboard रोज्नुहोस् र अरू एपमा सिधै रोमन अक्षरबाट नेपाली लेख्नुहोस्। टाइपिङ प्याड पनि सँगै आउँछ। यो डिजिटल हस्ताक्षर नभएको प्रिभ्यु हो: स्वचालित परीक्षण पास गरेको छ, तर Windows 10 वा 11 मा Office, ब्राउजर र अरू एपमा हातैले जाँच गर्न बाँकी छ।', {links: [['Windows प्रिभ्यु र सेटअप', '/windows/']]}], ['डिसेम्बर २०२६: Mac 0.1.7 र अझ सही सुझाव', 'Mac 0.1.7, Windows प्रिभ्यु र ब्राउजर प्याडले अद्यावधिक इन्जिन प्रयोग गर्छन्। भरपर्दो नेपाली शब्दसूचीले सुझावको क्रम मिलाउँछ, शब्दकोशमा नभएका शब्दका लागि धेरै हिज्जे आउँछन्, ma र pani वरपरका शब्द हेरेर म वा मा, पनि वा पानी बन्छन्, र sansthanharuko जस्ता जोडिएका अन्त्य सही पढिन्छन्। Mac मा Keyboard setup → Install Keyboard ले एकै चरणमा सिस्टम किबोर्ड थपेर चालु गर्छ।', {links: [['Mac डाउनलोड र सेटअप', '/mac/']]}], ['डिसेम्बर २०२६: सार्वजनिक बेन्चमार्कको नतिजा', 'डिसेम्बर ७, २०२६ मा प्रकाशित Nepalipi को सार्वजनिक लिप्यन्तरण बेन्चमार्क (v1.1.0, शब्द सेट, पहिलो सुझाव) मा NepType ले All Nepali मोडमा 63.17% र Nepali + EN मोडमा 55.89% पायो। सोही पृष्ठमा Nepalipi 54.08% र Google Input Tools 34.31% मा छन्। NepType यिनै सार्वजनिक परीक्षण सेटसँग जाँच्दै विकास गरिएको हो, त्यसैले यो नतिजालाई नयाँ परीक्षा नभई सुधार नबिग्रेको जाँचका रूपमा बुझ्नुहोस्।', {links: [['Nepalipi बेन्चमार्कको नतिजा', 'https://nepalipi.github.io/benchmark'], ['NepType कसरी चलाइयो', 'https://github.com/anuphunt/nep-type/tree/main/evaluation/nepalipi/benchmark-v1.1.0']]}], ['अन्य प्लेटफर्महरू', 'iPhone एप App Store मा र Android एप Google Play मा उपलब्ध छ। Linux एप छिट्टै आउँदैछ। त्यतिन्जेल Linux मा ब्राउजरको टाइपिङ प्याड प्रयोग गर्न मिल्छ।', {links: [['सबै प्लेटफर्महरू', '/download/']]}]], link: 'GitHub मा प्रगति हेर्नुहोस्'}
  }
};

Object.assign(pages, legalPages);
