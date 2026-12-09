// No-op replacement for @vercel/analytics in the desktop build.
export function inject() {}
export function track() {}
export function pageview() {}
export default { inject, track, pageview };
