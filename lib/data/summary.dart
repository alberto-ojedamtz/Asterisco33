/// Lectura cómoda del resumen JSON que calcula el núcleo Rust a partir del anillo.
class RingSummary {
  RingSummary(this.raw);
  final Map<String, dynamic> raw;

  Map<String, dynamic> get device => _map(raw['device']);
  Map<String, dynamic> get vitals => _map(raw['vitals']);

  /// Noches de la más antigua a la más reciente.
  List<Night> get nights =>
      ((raw['nights'] as List?) ?? []).map((n) => Night(_map(n))).toList();

  /// Noche de la que despertaste el día [ymd] (o la última disponible).
  Night? nightFor(String? ymd) {
    final all = nights;
    if (all.isEmpty) return null;
    if (ymd == null) return all.last;
    final matches = all.where((n) => n.wakeYmd == ymd).toList();
    if (matches.isEmpty) return null;
    matches.sort((a, b) => (a.inBedH ?? 0).compareTo(b.inBedH ?? 0));
    return matches.last; // la más larga, para que una siesta no tape la noche
  }

  Map<String, DayActivity> get activityDaily {
    final m = _map(raw['activity_daily']);
    return m.map((k, v) => MapEntry(k, DayActivity(k, _map(v))));
  }

  /// 96 franjas de 15 min con el exceso de MET promedio (0 = en reposo).
  List<double>? profileFor(String ymd) {
    final arr = _map(raw['activity_profile'])[ymd] as List?;
    return arr?.map((e) => (e as num).toDouble()).toList();
  }

  int? get batteryPct => (device['battery_pct'] as num?)?.toInt();
  String? get lastSync {
    final d = device['synced'];
    final hm = device['synced_hm'];
    return d == null ? null : '$d $hm';
  }

  static Map<String, dynamic> _map(Object? v) =>
      v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
}

class Night {
  Night(this.j);
  final Map<String, dynamic> j;

  String? get wakeYmd => j['wake_ymd'] as String?;
  String get start => j['start'] as String? ?? '';
  String get end => j['end'] as String? ?? '';
  double? get inBedH => _d(j['in_bed_h']);
  double? get hrv => _d(j['hrv_ms']);
  double? get rhr => _d(j['rhr']);
  double? get skinTemp => _d(j['skin_temp']);
  double? get deepPct => _d(j['deep_pct']);
  double? get lightPct => _d(j['light_pct']);
  double? get remPct => _d(j['rem_pct']);
  double? get wakePct => _d(j['wake_pct']);
  double? get efficiency => _d(j['efficiency']);
  String? get stagingSource => j['staging_source'] as String?;
  Map<String, dynamic> get metrics =>
      j['metrics'] is Map ? Map<String, dynamic>.from(j['metrics'] as Map) : {};

  /// Fases por celda (1 profundo, 2 ligero, 3 REM, 4 despierto, 0 sin dato).
  List<int> get stages {
    final s = (j['stages_full'] as List?) ?? (j['stages'] as List?) ?? const [];
    return s.map((e) => (e as num?)?.toInt() ?? 0).toList();
  }

  bool get hasStages => deepPct != null && lightPct != null && remPct != null;

  /// Horas dormidas: tiempo en cama menos lo despierto.
  double? get asleepH {
    final m = _d(metrics['asleep_min']);
    if (m != null) return m / 60;
    final bed = inBedH;
    if (bed == null) return null;
    final awake = wakePct ?? (efficiency != null ? 100 - efficiency! : 0);
    return bed * (1 - awake / 100);
  }

  double? stageHours(double? pct) =>
      pct == null || inBedH == null ? null : inBedH! * pct / 100;

  double? get spo2 => _d(j['spo2_mean']);
  double? get breathRate => _d(j['breath_rate']);
  int? get awakenings => (metrics['awakenings'] as num?)?.toInt();
  double? get latencyMin => _d(metrics['sol_min']);

  /// HR durante la noche, en orden (para la gráfica).
  List<double> get hrSeries => (((j['series'] as Map?)?['hr'] as List?) ?? const [])
      .whereType<num>()
      .map((e) => e.toDouble())
      .toList();

  /// Puntuación de sueño (0–100). Usa la del núcleo (basada en normas publicadas:
  /// NSF 2015/2017) cuando la noche tiene fases completas; si no, una estimación
  /// propia con duración, eficiencia y fases. No es la puntuación de Oura.
  int? score(double goalH) {
    final core = _d((j['sleep_score'] as Map?)?['score']);
    if (core != null) return core.round();
    final asleep = asleepH;
    if (asleep == null) return null;
    double clamp01(double v) => v.clamp(0, 1).toDouble();
    final dur = clamp01(asleep / goalH);
    final eff = efficiency ?? (wakePct != null ? 100 - wakePct! : null);
    final effS = eff == null ? 0.7 : clamp01((eff - 70) / 25);
    final deepS = deepPct == null ? 0.7 : clamp01(deepPct! / 15);
    final remS = remPct == null ? 0.7 : clamp01(remPct! / 20);
    return ((0.45 * dur + 0.2 * effS + 0.15 * deepS + 0.2 * remS) * 100).round();
  }
}

class DayActivity {
  DayActivity(this.ymd, this.j);
  final String ymd;
  final Map<String, dynamic> j;
  int get steps => (j['steps'] as num?)?.toInt() ?? 0;
  int get totalKcal => (j['total_kcal'] as num?)?.toInt() ?? 0;
  int get activeKcal => (j['active_kcal'] as num?)?.toInt() ?? 0;
  double get distanceKm => ((j['distance_m'] as num?)?.toDouble() ?? 0) / 1000;
}

/// Un periodo de movimiento detectado en el perfil de 15 minutos.
class ActivePeriod {
  ActivePeriod(this.startBucket, this.endBucket, this.avgExcess);
  final int startBucket; // incluido
  final int endBucket; // excluido
  final double avgExcess;

  int get minutes => (endBucket - startBucket) * 15;
  String get start => bucketTime(startBucket);
  String get end => bucketTime(endBucket);
  String get intensity => avgExcess >= 5
      ? 'Alta'
      : avgExcess >= 2.5
          ? 'Moderada'
          : 'Ligera';

  static String bucketTime(int b) {
    final m = b * 15;
    return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
  }
}

/// Busca tramos de al menos 30 min con movimiento claro (≥ ~2,5 MET).
List<ActivePeriod> detectActivePeriods(List<double> profile) {
  const threshold = 1.5;
  final out = <ActivePeriod>[];
  int? start;
  for (var i = 0; i <= profile.length; i++) {
    final active = i < profile.length && profile[i] >= threshold;
    if (active) {
      start ??= i;
    } else if (start != null) {
      if (i - start >= 2) {
        final seg = profile.sublist(start, i);
        out.add(ActivePeriod(start, i, seg.reduce((a, b) => a + b) / seg.length));
      }
      start = null;
    }
  }
  return out;
}

double? _d(Object? v) => v is num ? v.toDouble() : null;

String ymdOf(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
