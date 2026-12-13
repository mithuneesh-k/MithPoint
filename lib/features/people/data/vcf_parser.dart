class ParsedVcfContact {
  const ParsedVcfContact({
    required this.fullName,
    this.phones = const [],
    this.emails = const [],
    this.organisation = '',
    this.jobTitle = '',
    this.birthday,
    this.address = '',
    this.notes = '',
    this.tags = const [],
    this.relationshipHints = const [],
  });

  final String fullName;
  final List<String> phones;
  final List<String> emails;
  final String organisation;
  final String jobTitle;
  final String? birthday;
  final String address;
  final String notes;
  final List<String> tags;
  final List<String> relationshipHints;
}

class VcfParser {
  static List<ParsedVcfContact> parse(String rawContent) {
    // Unfold RFC 2426 / 6350 folded lines (CRLF/LF followed by space or tab)
    final unfolded = rawContent
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(RegExp(r'\n[ \t]'), '');

    final lines = unfolded.split('\n');
    final results = <ParsedVcfContact>[];

    var inCard = false;
    var fn = '';
    var nName = '';
    final phones = <String>[];
