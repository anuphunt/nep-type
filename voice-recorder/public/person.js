// Checks shared by the page and the server.
export const isEmail = text => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(text);
/** The bare X handle from "@name", "name" or a profile link; '' when left empty, null when it is not one. */
export function xHandle(text) {
  const handle = text.trim().replace(/^(https?:\/\/)?((www|mobile)\.)?(x|twitter)\.com\//i, '').replace(/^@/, '').replace(/[/?#].*$/, '');
  return handle === '' && text.trim() === '' ? '' : /^[A-Za-z0-9_]{1,15}$/.test(handle) ? handle : null;
}
