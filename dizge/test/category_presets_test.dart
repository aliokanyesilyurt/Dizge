import 'package:dizge/data/app_store.dart';
import 'package:dizge/models/task.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// E1–E2 — hazır kategoriler kaybolmaz, özeller silinebilir.
void main() {
  setUp(() => AppData.categories = List.of(kPresetCategories));

  List<String> names() => AppData.categories.map((c) => c.name).toList();
  final presetNames = kPresetCategories.map((c) => c.name).toList();

  group('E1 — hazırlar her zaman listede', () {
    test('sunucu yalnız özel kategori döndürünce hazırlar kalır', () {
      AppStore().mergeJson({
        'categories': [
          {'name': 'Spor', 'colorHex': 'FF34E39B'},
        ],
      });
      expect(names(), [...presetNames, 'Spor']);
    });

    test('kayıttan yüklerken de hazırlar kalır', () {
      AppStore().loadJson({
        'categories': [
          {'name': 'Okul', 'colorHex': 'FF38BDF8'},
        ],
      });
      expect(names(), [...presetNames, 'Okul']);
    });

    test('hazırdaki ad ve renk değişikliği korunur', () {
      AppStore().mergeJson({
        'categories': [
          {'name': 'Sosyal', 'colorHex': 'FFFF3D8B', 'label': 'Arkadaşlar'},
        ],
      });
      final sosyal = AppData.categories.firstWhere((c) => c.name == 'Sosyal');
      expect(sosyal.label, 'Arkadaşlar');
      expect(sosyal.color, const Color(0xFFFF3D8B));
      expect(names(), presetNames);
    });
  });

  group('E2 — silme', () {
    test('özel kategori silinir, hazır silinmez', () {
      final store = AppStore();
      store.addCategory(const TaskCategory('Spor', Color(0xFF34E39B)));
      store.removeCategory('Spor');
      store.removeCategory('Sosyal');
      expect(names(), presetNames);
    });

    test('silinen kategoriyi taşıyan iş adını ve rengini korur', () {
      final store = AppStore();
      store.addCategory(const TaskCategory('Spor', Color(0xFF34E39B)));
      final task = Task(
        title: 'Koşu',
        date: DateTime(2026, 10, 7),
        color: const Color(0xFF34E39B),
        categoryName: 'Spor',
      );
      store.removeCategory('Spor');
      expect(task.categoryName, 'Spor');
      expect(task.color, const Color(0xFF34E39B));
    });

    test('varsayılan ada dönüş özel adı kaldırır', () {
      const c = TaskCategory('Sosyal', Color(0xFFA78BFA), customLabel: 'X');
      expect(c.copyWith(clearLabel: true).label, 'Sosyal');
    });
  });
}
