class TrendBarData {
  final String label;
  final double total;
  final DateTime? periodStart;
  final DateTime? periodEnd;

  TrendBarData(this.label, this.total, {this.periodStart, this.periodEnd});
}
