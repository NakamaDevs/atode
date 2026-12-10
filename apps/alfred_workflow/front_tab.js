// Prints the URL and the title of the frontmost browser tab as JSON
// (GH28-AC7): {"url": "...", "title": "..."}. For an app that is not one
// of the browsers below, or a browser with no window, it prints {}.
//
// Run it with: osascript -l JavaScript front_tab.js
//
// macOS asks one time for each browser if Alfred may control it.
ObjC.import('AppKit');

// Safari names its tab "currentTab" and the title "name".
const safari = ['com.apple.Safari', 'com.apple.SafariTechnologyPreview'];

// The browsers with the scripting dictionary of Chrome.
const chromium = [
  'com.google.Chrome',
  'company.thebrowser.Browser',
  'com.brave.Browser',
  'com.microsoft.edgemac',
];

function run() {
  const front = $.NSWorkspace.sharedWorkspace.frontmostApplication;
  const id = front.isNil() ? '' : ObjC.unwrap(front.bundleIdentifier);
  try {
    if (safari.includes(id)) {
      const tab = Application(id).windows[0].currentTab;
      return JSON.stringify({ url: tab.url(), title: tab.name() });
    }
    if (chromium.includes(id)) {
      const tab = Application(id).windows[0].activeTab;
      return JSON.stringify({ url: tab.url(), title: tab.title() });
    }
  } catch (error) {
    // No window, or no permission to control the browser.
  }
  return '{}';
}
