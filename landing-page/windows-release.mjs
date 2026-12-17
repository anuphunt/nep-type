// A pending build must never become a public installer link or download schema.
export function windowsDownload(release) {
  if (release.verified !== true) return null;
  if (!/^\d+\.\d+\.\d+-preview\.\d+$/.test(release.version) ||
      !/^[a-f0-9]{64}$/.test(release.sha256) ||
      !/^[a-f0-9]{40}$/.test(release.sourceCommit) ||
      !Number.isSafeInteger(release.bytes) || release.bytes <= 0 ||
      release.signing !== 'unsigned' || typeof release.systemKeyboard !== 'boolean') {
    throw Error('Windows release requires verified preview metadata.');
  }
  const expected = `https://github.com/anuphunt/nep-type/releases/download/windows-v${release.version}/NepType-${release.version}-windows-x64-setup.exe`;
  if (release.url !== expected || !/^https:\/\/github\.com\/anuphunt\/nep-type\/actions\/runs\/\d+$/.test(release.verificationUrl)) {
    throw Error('Windows release must link the immutable installer and its verification run.');
  }
  return release;
}

export function windowsPage(release, locale) {
  const ready = Boolean(release);
  const source = 'https://github.com/anuphunt/nep-type/tree/main/platforms/windows';
  // The combined installer adds a keyboard for every account on the PC; the earlier preview was a per-user pad.
  if (release?.systemKeyboard) return keyboardPage(release, locale, source);
  if (locale === 'ne') return {
    title: 'Windows मा नेपाली टाइपिङ | NepType लिनुहोस्',
    heading: 'Windows का लागि NepType।',
    description: 'Windows 10 वा 11 चल्ने Intel वा AMD x64 कम्प्युटरमा अफलाइन नेपाली लेख्न NepType डाउनलोड गर्नुहोस्।',
    sections: [
      [ready ? 'NepType इन्स्टल गर्नुहोस्' : 'Windows डाउनलोडको तयारी हुँदैछ', ready ? 'Windows 10 वा 11 चल्ने Intel वा AMD 64-bit (x64) कम्प्युटरका लागि। ARM64 मा परीक्षण गरिएको छैन।' : 'इन्स्टलरको जाँच पूरा भएपछि डाउनलोड उपलब्ध हुनेछ। अहिले ब्राउजर प्याड प्रयोग गर्न सक्नुहुन्छ।', ready ? {
        steps: ['NepType को .exe इन्स्टलर डाउनलोड गरेर खोल्नुहोस्।', 'इन्स्टल गर्ने निर्देशन पालना गर्नुहोस्। एप तपाईंको प्रयोगकर्ता खातामा इन्स्टल हुन्छ।', 'Start बाट NepType खोल्नुहोस्।'],
        note: 'इन्स्टलरमा डिजिटल हस्ताक्षर छैन। Windows वा ब्राउजरले SmartScreen वा अपरिचित प्रकाशकको चेतावनी देखाउन सक्छ।'
      } : {links: [['ब्राउजरमा नेपाली लेख्नुहोस्', '/#try']]}],
      ['नेपालीमा लेख्नुहोस्', 'Roman input मा namaste लेख्दा नमस्ते आउँछ। चिनेका अंग्रेजी शब्द राख्न Nepali + EN वा नेपाली अक्षरका लागि All Nepali रोज्नुहोस्।'],
      ['पाठ प्रयोग गर्नुहोस्', 'Ctrl+1–3 बाट देखिएको हिज्जे रोजेर तयार पाठ कपी वा सेभ गर्नुहोस्। प्याड अफलाइन चल्छ। हालको मस्यौदा र मोड यही कम्प्युटरमा रहन्छन्। Clear ले मस्यौदाको पाठ हटाउँछ। रोजेका हिज्जे स्थानीय रूपमा सम्झिन्छ। यो संस्करणले सिस्टम किबोर्ड इन्स्टल गर्दैन।'],
      ['NepType हटाउनुहोस्', 'Windows Settings > Apps > Installed apps > NepType > Uninstall रोज्नुहोस्।'],
      ['स्रोतबाट बिल्ड गर्ने तरिका', 'डेभलपरले खुला स्रोत रिपोजिटरीबाट पनि एप बिल्ड गर्न सक्छन्।', {links: [['स्रोत र बिल्ड गर्ने निर्देशन', source], ...(ready ? [['चेकसम फाइल', release.url + '.sha256']] : [])]}]
    ], link: 'Windows को स्रोत हेर्नुहोस्'
  };
  return {
    title: 'Nepali Typing for Windows — Offline Typing Pad | NepType',
    heading: 'Type Nepali offline on Windows.',
    description: 'Download NepType for Windows. Type Nepali offline on Windows 10 or 11, on Intel or AMD x64 computers.',
    sections: [
      [ready ? 'Install NepType' : 'Windows download in preparation', ready ? 'For Windows 10 or 11 on Intel or AMD 64-bit (x64) computers. ARM64 has not been tested.' : 'The download will appear after installer checks pass. You can use the browser pad now.', ready ? {
        steps: ['Download and open the NepType .exe installer.', 'Follow the installer steps to install for your user account.', 'Open NepType from Start.'],
        note: 'The installer is not digitally signed. Windows or your browser may show a SmartScreen or unknown-publisher warning.'
      } : {links: [['Type Nepali in your browser', '/#try']]}],
      ['Write in Nepali', 'Type namaste in the Roman input field to get नमस्ते. Use Nepali + EN to keep recognized English words, or choose All Nepali.'],
      ['Use your text', 'Choose a visible spelling with Ctrl+1–3, then copy or save the output. The pad works offline and restores your current draft and mode on this computer. Clear removes the draft text. Selected spellings are remembered locally. This preview does not install a system keyboard.'],
      ['Remove NepType', 'Use Windows Settings > Apps > Installed apps > NepType > Uninstall.'],
      ['Build from source', 'Developers can also build the app from its open-source repository.', {links: [['Source and build instructions', source], ...(ready ? [['Checksum file', release.url + '.sha256']] : [])]}]
    ], link: 'View Windows source'
  };
}

// Windows 0.1.7-preview.1 and earlier step through all three modes with one shortcut.
// Later builds use the Mac's rules: one shortcut for English on/off, one for the Nepali modes.
const lastCycleVersion = [0, 1, 7, 1];
export function windowsModeSwitch(version) {
  const parts = /^(\d+)\.(\d+)\.(\d+)-preview\.(\d+)$/.exec(version ?? '')?.slice(1).map(Number);
  if (!parts) return false;
  for (let i = 0; i < parts.length; i++) if (parts[i] !== lastCycleVersion[i]) return parts[i] > lastCycleVersion[i];
  return false;
}
const modeShortcuts = {
  en: 'Ctrl+Shift+Space turns English on and off, and Ctrl+Shift+Alt+Space switches between Nepali + EN and All Nepali, the same as Option-Z and Option-Shift-Z on the Mac. English stays on only in the app where you turned it on.',
  ne: 'Ctrl+Shift+Space ले English खोल्छ र बन्द गर्छ, Ctrl+Shift+Alt+Space ले Nepali + EN र All Nepali बीच फेर्छ। Mac मा Option-Z र Option-Shift-Z ले यही गर्छन्। English जुन एपमा खोल्नुभयो, त्यही एपमा मात्र रहन्छ।'
};
const cycleShortcut = {
  en: 'Ctrl+Shift+Space switches between Nepali + EN, All Nepali and English.',
  ne: 'Ctrl+Shift+Space ले Nepali + EN, All Nepali र English बीच फेर्छ।'
};

function keyboardPage(release, locale, source) {
  const modes = (windowsModeSwitch(release.version) ? modeShortcuts : cycleShortcut)[locale === 'ne' ? 'ne' : 'en'];
  const links = {links: [[locale === 'ne' ? 'स्रोत र बिल्ड गर्ने निर्देशन' : 'Source and build instructions', source], [locale === 'ne' ? 'चेकसम फाइल' : 'Checksum file', release.url + '.sha256']]};
  if (locale === 'ne') return {
    title: 'Windows का लागि नेपाली किबोर्ड (प्रिभ्यु) | NepType',
    heading: 'Windows का लागि नेपाली किबोर्ड।',
    description: 'Win+Space थिचेर अरू Windows एपमा रोमन अक्षरबाट नेपाली लेख्नुहोस्: namaste लेख्दा नमस्ते आउँछ। Windows 10 वा 11 (x64) का लागि निःशुल्क प्रिभ्यु, डिजिटल हस्ताक्षर बिनाको।',
    sections: [
      ['NepType इन्स्टल गर्नुहोस्', 'Windows 10 वा 11 चल्ने Intel वा AMD 64-bit (x64) कम्प्युटरका लागि। ARM64 मा परीक्षण गरिएको छैन।', {
        steps: ['NepType को पुरानो टाइपिङ प्याड इन्स्टल गर्नुभएको छ भने पहिले Windows Settings > Apps > Installed apps बाट हटाउनुहोस्।', 'NepType को .exe इन्स्टलर डाउनलोड गरेर खोल्नुहोस्। किबोर्ड यो कम्प्युटरका सबै प्रयोगकर्ताका लागि इन्स्टल हुने भएकाले Windows ले एडमिनिस्ट्रेटरको अनुमति माग्छ।', 'सेटअपले तपाईंको खातामा किबोर्ड चालु गर्ने विकल्प दिन्छ। अरू खाताले Settings > Time & language > Language & region बाट NepType Nepali Keyboard थप्न सक्छन्।', 'Win+Space थिचेर NepType Nepali Keyboard रोज्नुहोस्।'],
        note: 'यो डिजिटल हस्ताक्षर नभएको प्रिभ्यु हो। Windows वा ब्राउजरले SmartScreen वा अपरिचित प्रकाशकको चेतावनी देखाउन सक्छ। यसले स्वचालित परीक्षण पास गरेको छ, तर Windows 10 वा 11 मा Office, ब्राउजर र अरू एपमा हातैले जाँच गर्न बाँकी छ।'
      }],
      ['नेपालीमा लेख्नुहोस्', 'Win+Space बाट NepType Nepali Keyboard रोज्नुहोस्। namaste जस्तो रोमन शब्द लेखेर Space थिच्दा नमस्ते आउँछ। सुझाव झ्यालमा अरू हिज्जे देखिन्छन्: Ctrl+1 ले तपाईंले लेखेकै शब्द राख्छ, Ctrl+2–4 ले अरू हिज्जे रोज्छ। ' + modes],
      ['पाठ प्रयोग गर्नुहोस्', 'किबोर्डले अरू एपमा सिधै लेख्छ र अफलाइन चल्छ। पासवर्ड, वेब ठेगाना, इमेल र नम्बरका फिल्डमा यसले केही फेर्दैन। टाइपिङ प्याड पनि सँगै आउँछ: Start बाट NepType खोलेर लेख्न, हिज्जे रोज्न र पाठ कपी गर्न सकिन्छ। यो प्रिभ्यु सबै एपमा जाँचिएको छैन। टर्मिनल, एडमिनिस्ट्रेटरका रूपमा चलेका एप र रिमोट सेसनमा अझै जाँच भएको छैन।'],
      ['NepType हटाउनुहोस्', 'पहिले अर्को किबोर्डमा जानुहोस्। त्यसपछि Windows Settings > Apps > Installed apps > NepType > Uninstall रोज्नुहोस्। खुला एपले किबोर्ड प्रयोग गरिरहेको छ भने Windows ले बाँकी फाइल रिस्टार्टपछि हटाउँछ।'],
      ['स्रोतबाट बिल्ड गर्ने तरिका', 'डेभलपरले खुला स्रोत रिपोजिटरीबाट पनि एप बिल्ड गर्न सक्छन्।', links]
    ], link: 'Windows को स्रोत हेर्नुहोस्'
  };
  return {
    title: 'Nepali Keyboard for Windows (Preview) | NepType',
    heading: 'A Nepali keyboard for Windows.',
    description: 'Type Nepali in other Windows apps with Roman letters: press Win+Space, type namaste, get नमस्ते. A free, unsigned preview for Windows 10 or 11 (x64).',
    sections: [
      ['Install NepType', 'For Windows 10 or 11 on Intel or AMD 64-bit (x64) computers. ARM64 has not been tested.', {
        steps: ['If you installed an earlier NepType typing pad, remove it first in Windows Settings > Apps > Installed apps.', 'Download and open the NepType .exe installer. Windows asks for administrator approval because the keyboard is installed for every user of the PC.', 'Setup offers to turn the keyboard on for your account. Other accounts can add NepType Nepali Keyboard in Settings > Time & language > Language & region.', 'Press Win+Space and choose NepType Nepali Keyboard.'],
        note: 'This is an unsigned preview. Windows or your browser may show a SmartScreen or unknown-publisher warning. It has passed automated tests, but has not yet been checked by hand in Office, browsers and other apps on Windows 10 or 11.'
      }],
      ['Write in Nepali', 'Choose NepType Nepali Keyboard with Win+Space. Type a Roman word such as namaste and press Space to get नमस्ते. The suggestion window shows other spellings: Ctrl+1 keeps what you typed and Ctrl+2–4 pick the other choices. ' + modes],
      ['Use your text', 'The keyboard types directly into other apps and works offline. It leaves password, web address, email and number fields alone. The typing pad is still included: open NepType from Start to write, choose spellings and copy text. This preview has not been tested in every app, and terminals, apps run as administrator and remote sessions are still untested.'],
      ['Remove NepType', 'Switch to another keyboard first, then use Windows Settings > Apps > Installed apps > NepType > Uninstall. If an open app is still using the keyboard, Windows removes the remaining files after a restart.'],
      ['Build from source', 'Developers can also build the app from its open-source repository.', links]
    ], link: 'View Windows source'
  };
}
