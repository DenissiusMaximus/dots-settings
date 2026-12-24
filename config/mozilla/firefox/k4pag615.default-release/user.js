// Use Google location service directly (Wi-Fi based, metres) instead of geoclue (city level here)
user_pref("geo.provider.use_geoclue", false);

// Load pinned tabs only when clicked, not all at startup
user_pref("browser.sessionstore.restore_pinned_tabs_on_demand", true);
