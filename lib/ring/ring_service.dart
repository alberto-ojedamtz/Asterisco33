import 'dart:async';
import 'dart:io';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../src/rust/api/ring.dart';
import 'key_store.dart';

/// Conecta con el anillo por Bluetooth y le pasa los bytes al núcleo Rust.
///
/// Dart solo mueve bytes: escanea, conecta, se suscribe a las notificaciones y
/// escribe lo que Rust pide. El protocolo vive en Rust (open_oura).
class RingService {
  RingService(this.keys);

  final KeyStore keys;

  static const _scanTimeout = Duration(seconds: 15);
  static const _enableTimeout = Duration(seconds: 30);

  Future<String> dbPath() async {
    final dir = await getApplicationSupportDirectory();
    return '${dir.path}${Platform.pathSeparator}oura.db';
  }

  /// Busca el anillo, conecta y ejecuta [action] con un [RingLink] listo.
  /// Siempre desconecta al terminar.
  Future<T> withRing<T>(
    Future<T> Function(RingLink link) action, {
    void Function(String)? onStatus,
  }) async {
    final status = onStatus ?? (_) {};

    if (await FlutterBluePlus.isSupported == false) {
      throw RingException('Este teléfono no tiene Bluetooth LE.');
    }
    if (Platform.isAndroid &&
        FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
      try {
        await FlutterBluePlus.turnOn();
      } catch (_) {}
    }
    await FlutterBluePlus.adapterState
        .where((s) => s == BluetoothAdapterState.on)
        .first
        .timeout(const Duration(seconds: 10),
            onTimeout: () =>
                throw RingException('Enciende el Bluetooth y vuelve a intentar.'));

    status('Buscando el anillo…');
    final device = await _findRing();

    status('Conectando…');
    await device.connect(license: License.nonprofit, timeout: const Duration(seconds: 20));

    final link = RingLink();
    final subs = <StreamSubscription>[];
    try {
      if (Platform.isAndroid) {
        // El anillo exige un enlace cifrado (bond). Un anillo recién restablecido
        // acepta el bond de cualquiera; uno ya emparejado con esta app lo recuerda.
        final bond = await device.bondState.first;
        if (bond != BluetoothBondState.bonded) {
          status('Vinculando con el teléfono…');
          try {
            await device.createBond();
          } catch (_) {
            // Algunos firmwares crean el bond solos al cifrar; seguimos.
          }
        }
      }

      status('Preparando la conexión…');
      final services = await device.discoverServices();
      final serviceUuid = Guid(ouraServiceUuid());
      final service = services.firstWhere(
        (s) => s.serviceUuid == serviceUuid,
        orElse: () => throw RingException('No encontré el servicio de Oura en este dispositivo.'),
      );
      final writeChar = service.characteristics.firstWhere(
        (c) => c.characteristicUuid == Guid(ouraWriteUuid()),
        orElse: () => throw RingException('Falta la característica de escritura.'),
      );

      for (final c in service.characteristics) {
        if (c.properties.notify || c.properties.indicate) {
          subs.add(c.onValueReceived.listen((v) => link.pushFrame(data: v)));
          device.cancelWhenDisconnected(subs.last);
          await c.setNotifyValue(true);
        }
      }

      // Escribe en orden, una trama a la vez, todo lo que Rust quiera enviar.
      var queue = Future<void>.value();
      subs.add(link.outgoing().listen((frame) {
        queue = queue.then((_) => writeChar.write(frame)).catchError((Object e) {
          link.cancel(reason: 'Error al escribir en el anillo: $e');
        });
      }));
      subs.add(device.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected) {
          link.cancel(reason: 'El anillo se desconectó.');
        }
      }));

      await keys.saveRemoteId(device.remoteId.str);
      return await action(link);
    } finally {
      for (final s in subs) {
        await s.cancel();
      }
      try {
        await device.disconnect();
      } catch (_) {}
    }
  }

  Future<BluetoothDevice> _findRing() async {
    final remembered = await keys.remoteId();
    final service = Guid(ouraServiceUuid());

    // Si ya está conectado (por ejemplo, por el sistema), úsalo.
    for (final d in FlutterBluePlus.connectedDevices) {
      if (remembered != null && d.remoteId.str == remembered) return d;
    }

    ScanResult? best;
    final sub = FlutterBluePlus.onScanResults.listen((results) {
      for (final r in results) {
        final isRemembered = remembered != null && r.device.remoteId.str == remembered;
        if (isRemembered) {
          best = r;
          FlutterBluePlus.stopScan();
          return;
        }
        if (best == null || r.rssi > best!.rssi) best = r;
      }
    });
    try {
      await FlutterBluePlus.startScan(
        withServices: [service],
        timeout: _scanTimeout,
      );
      await FlutterBluePlus.isScanning.where((s) => s == false).first;
    } finally {
      await sub.cancel();
    }
    final found = best;
    if (found == null) {
      throw RingException(
          'No encontré el anillo. Ponlo en el cargador, cerca del teléfono, '
          'y asegúrate de que la app de Oura esté cerrada.');
    }
    return found.device;
  }

  /// Empareja un anillo restablecido de fábrica y guarda la clave al instante.
  ///
  /// Activar las mediciones es un paso aparte: si el anillo no contesta, el
  /// emparejamiento sigue siendo válido y se puede reintentar desde Ajustes.
  Future<({PairResult pair, String? measurementsError})> pair(
      {void Function(String)? onStatus}) {
    return withRing((link) async {
      onStatus?.call('Instalando una clave nueva en el anillo…');
      final existing = await keys.keyHex();
      final result = await link.pair(existingKeyHex: existing);
      await keys.saveKey(result.keyHex, result.serial);
      onStatus?.call('Clave guardada. Activando mediciones de pulso y SpO2…');
      String? error;
      try {
        await link
            .enableMeasurements(keyHex: result.keyHex)
            .timeout(_enableTimeout);
      } catch (e) {
        link.cancel(reason: 'tiempo agotado');
        error = '$e';
      }
      return (pair: result, measurementsError: error);
    }, onStatus: onStatus);
  }

  Future<SyncResult> sync({
    void Function(String)? onStatus,
    void Function(SyncProgress)? onProgress,
  }) async {
    final key = await keys.keyHex();
    if (key == null) {
      throw RingException('Primero empareja el anillo.');
    }
    final path = await dbPath();
    return withRing((link) async {
      final sub = link.progress().listen((p) => onProgress?.call(p));
      try {
        return await link.sync_(dbPath: path, keyHex: key);
      } finally {
        await sub.cancel();
      }
    }, onStatus: onStatus);
  }

  Future<List<String>> enableMeasurements({void Function(String)? onStatus}) async {
    final key = await keys.keyHex();
    if (key == null) throw RingException('Primero empareja el anillo.');
    return withRing(
        (link) => link.enableMeasurements(keyHex: key).timeout(_enableTimeout,
            onTimeout: () => throw RingException(
                'El anillo no respondió. Ponlo en el cargador y vuelve a intentar.')),
        onStatus: onStatus);
  }
}

class RingException implements Exception {
  RingException(this.message);
  final String message;
  @override
  String toString() => message;
}
