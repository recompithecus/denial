import 'package:denial_desktop/src/widgets/connectivity/data_saver.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:test/test.dart';

void main() {
  test('Data Saver starts off and the tile turns it on and off', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(dataSaverProvider), isFalse);
    container.read(dataSaverProvider.notifier).toggle();
    expect(container.read(dataSaverProvider), isTrue);
    container.read(dataSaverProvider.notifier).toggle();
    expect(container.read(dataSaverProvider), isFalse);
  });

  test('its mark has an id of its own', () {
    expect(const DataSaverStatusMark().id, 'denial_desktop.dataSaver');
  });
}
