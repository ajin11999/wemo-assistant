/// Shared display & calculation helpers (zero external package dependencies).

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Formats an integer Rupiah amount with dot thousands separators, e.g. "Rp 150.000".
String formatIdr(int? amount) {
  if (amount == null) return '—';
  final negative = amount < 0;
  final digits = amount.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final posFromRight = digits.length - i;
    if (i > 0 && posFromRight % 3 == 0) buf.write('.');
    buf.write(digits[i]);
  }
  return '${negative ? '-' : ''}Rp $buf';
}

/// Readable short date, e.g. "18 Dec 2026".
String formatDateShort(int? timestampMs) {
  if (timestampMs == null) return '—';
  final d = DateTime.fromMillisecondsSinceEpoch(timestampMs);
  return '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';
}

/// ISO-style date, e.g. "2026-12-18".
String formatDateIso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Human-friendly label for a CRM maintenance item category.
String formatCategory(String raw) {
  const labels = {
    'bearing': 'Bearing',
    'chain': 'Chain',
    'sprocket': 'Sprocket',
    'oil': 'Engine Oil',
    'tire': 'Tire',
    'brake_pad': 'Brake Pad',
    'battery': 'Battery',
    'spark_plug': 'Spark Plug',
    'filter': 'Filter',
    'seal': 'Seal',
    'gasket': 'Gasket',
    'engine_part': 'Engine Part',
    'body_part': 'Body Part',
    'electrical': 'Electrical',
    'other': 'Other',
  };
  final known = labels[raw];
  if (known != null) return known;
  return raw
      .split('_')
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}

/// Computes warranty expiry ms from a start date + period value + unit ('days' | 'months').
int calculateWarrantyExpiryMs(int startMs, int periodValue, String periodUnit) {
  final start = DateTime.fromMillisecondsSinceEpoch(startMs);
  if (periodUnit == 'days') {
    return start.add(Duration(days: periodValue)).millisecondsSinceEpoch;
  }
  return DateTime(start.year, start.month + periodValue, start.day).millisecondsSinceEpoch;
}

/// Classifies a warranty expiry timestamp for badges and alerts.
({String label, int daysLeft, bool expired, bool urgent, bool soon}) describeWarranty(int expiryMs) {
  final expiry = DateTime.fromMillisecondsSinceEpoch(expiryMs);
  final now = DateTime.now();
  final daysLeft = expiry.difference(now).inDays;
  if (expiry.isBefore(now)) {
    return (label: 'Expired', daysLeft: daysLeft, expired: true, urgent: false, soon: false);
  }
  if (daysLeft <= 7) {
    final d = daysLeft <= 0 ? 1 : daysLeft;
    return (label: '${d}d left', daysLeft: d, expired: false, urgent: true, soon: true);
  }
  if (daysLeft <= 30) {
    return (label: '${daysLeft}d left', daysLeft: daysLeft, expired: false, urgent: false, soon: true);
  }
  return (label: 'Active', daysLeft: daysLeft, expired: false, urgent: false, soon: false);
}
