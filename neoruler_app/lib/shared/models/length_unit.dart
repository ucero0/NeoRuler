enum LengthUnit {
  mm('mm', 1),
  cm('cm', 10),
  m('m', 1000),
  inch('in', 25.4),
  ft('ft', 304.8);

  final String label;
  final double mmPerUnit;
  const LengthUnit(this.label, this.mmPerUnit);
}
