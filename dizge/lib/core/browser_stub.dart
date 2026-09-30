final _session = <String, String>{};

String? sessionGet(String key) => _session[key];

void sessionSet(String key, String value) => _session[key] = value;

void sessionRemove(String key) => _session.remove(key);

/// Tarayıcı dışında sekme kapatma diye bir şey yok.
void onBeforeUnload(bool Function() shouldWarn) {}
