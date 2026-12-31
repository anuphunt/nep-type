// With nothing saved, the package reads the theme already painted on the page and takes it
// for a Light or Dark choice. Reset it to its System default, without saving anything, so the
// header control shows System and the page keeps following the device.
import './theme-toggle.js';

let saved = null;
try { saved = localStorage.getItem('theme'); } catch { /* Storage blocked: follow the device. */ }
if (!['light', 'system', 'dark'].includes(saved)) window.dispatchEvent(new StorageEvent('storage', {key: 'theme', newValue: null}));
