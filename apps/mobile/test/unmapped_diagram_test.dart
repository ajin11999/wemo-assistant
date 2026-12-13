import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wemo_clerk/core/images/image_store.dart';
import 'package:wemo_clerk/core/settings/app_settings.dart';
import 'package:wemo_clerk/features/browse/data/catalog_repository.dart';
import 'package:wemo_clerk/features/browse/diagram_screen.dart';
import 'package:wemo_clerk/features/browse/fitment_controller.dart';
import 'package:wemo_clerk/features/browse/models.dart';

class _UnmappedCatalog extends Fake implements CatalogRepository {
  @override
  Future<AssemblyMeta?> assemblyMeta(String id) async => AssemblyMeta(
    id: id, machineId: 'honda', machineLabel: 'Honda', code: 'F-1', name: 'Wheel',
    width: null, height: null, hasImage: false,
  );

  @override
  Future<List<DiagramItem>> diagramItems(String assemblyId) async => const [
    DiagramItem(itemId: 'bearing', refNo: '2', centers: [], partName: 'Bearing',
        primaryNumber: '6203', basePartId: 'part'),
  ];

  @override
  Future<bool> fitmentAvailable(String machineId) async => false;

  @override
  Future<List<String>> assemblyOrder(String machineId) async => ['wheel'];
}

void main() {
  testWidgets('open and select an unmapped item even without an image', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = AppSettings(await SharedPreferences.getInstance());
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<CatalogRepository>(create: (_) => _UnmappedCatalog()),
        Provider(create: (_) => ImageStore()),
        Provider.value(value: settings),
        ChangeNotifierProvider(create: (_) => FitmentController()),
      ],
      child: const MaterialApp(home: DiagramScreen(assemblyId: 'wheel')),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Parts list'));
    await tester.pumpAndSettle();
    expect(find.text('6203 · No mapped dot'), findsOneWidget);
    await tester.tap(find.text('Bearing'));
    await tester.pumpAndSettle();
    expect(find.text('6203'), findsOneWidget);
    expect(find.text('Tap for full detail'), findsOneWidget);
  });
}
