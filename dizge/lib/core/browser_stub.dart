final _session = <String, String>{};

String? sessionGet(String key) => _session[key];

void sessionSet(String key, String value) => _session[key] = value;

void sessionRemove(String key) => _session.remove(key);

/// Tarayıcı dışında sekme kapatma diye bir şey yok.
void onBeforeUnload(bool Function() shouldWarn) {}

final _local = <String, String>{};

String? localGet(String key) => _local[key];

void localSet(String key, String value) => _local[key] = value;

void localRemove(String key) => _local.remove(key);

/// Tarayıcı dışında sayfadan ayrılma diye bir şey yok.
void onPageHide(void Function() callback) {}

void reloadPage() {}
