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
    final emails = <String>[];
    var org = '';
    var title = '';
    String? bday;
    var adr = '';
    final notesParts = <String>[];
    final tags = <String>{};
    final relHints = <String>[];

    void reset() {
      fn = '';
      nName = '';
      phones.clear();
      emails.clear();
      org = '';
      title = '';
      bday = null;
      adr = '';
      notesParts.clear();
      tags.clear();
      relHints.clear();
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final upper = line.toUpperCase();

      if (upper == 'BEGIN:VCARD') {
        inCard = true;
        reset();
        continue;
      }
      if (upper == 'END:VCARD') {
        if (inCard) {
          final resolvedName = fn.isNotEmpty ? fn : nName;
          if (resolvedName.isNotEmpty || phones.isNotEmpty || emails.isNotEmpty) {
            final combinedNotes = [
              if (adr.isNotEmpty) 'Address: $adr',
              ...notesParts,
            ].join('\n');
            results.add(ParsedVcfContact(
              fullName: resolvedName.isNotEmpty
                  ? resolvedName
                  : (phones.isNotEmpty ? phones.first : emails.first),
              phones: List.unmodifiable(phones.toSet().toList()),
              emails: List.unmodifiable(emails.toSet().toList()),
              organisation: org,
              jobTitle: title,
              birthday: bday,
              address: adr,
              notes: combinedNotes,
              tags: List.unmodifiable(tags.toList()),
              relationshipHints: List.unmodifiable(relHints),
            ));
          }
        }
        inCard = false;
        continue;
      }
      if (!inCard) continue;

      final colonIdx = line.indexOf(':');
      if (colonIdx <= 0) continue;
      final propPart = line.substring(0, colonIdx);
      final valuePart = _unescape(line.substring(colonIdx + 1).trim());
      final propName = propPart.split(';').first.toUpperCase();

      switch (propName) {
        case 'FN':
          fn = valuePart;
        case 'N':
          // N:Last;First;Middle;Prefix;Suffix
          final parts = valuePart
              .split(';')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();
          if (parts.length >= 2) {
            nName = '${parts[1]} ${parts[0]}'.trim();
          } else if (parts.isNotEmpty) {
            nName = parts.first;
          }
        case 'TEL':
          if (valuePart.isNotEmpty) phones.add(valuePart);
        case 'EMAIL':
          if (valuePart.isNotEmpty) emails.add(valuePart);
        case 'ORG':
          org = valuePart.replaceAll(';', ', ').replaceAll(RegExp(r',\s*$'), '');
        case 'TITLE':
          title = valuePart;
        case 'BDAY':
          if (valuePart.isNotEmpty) bday = valuePart;
        case 'ADR':
          final cleaned = valuePart
              .split(';')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .join(', ');
          if (cleaned.isNotEmpty) adr = cleaned;
        case 'NOTE':
          if (valuePart.isNotEmpty) notesParts.add(valuePart);
        case 'CATEGORIES':
          for (final t in valuePart.split(',')) {
            final clean = t.trim().replaceFirst(RegExp(r'^#+\s*'), '').trim();
            if (clean.isNotEmpty) tags.add(clean);
          }
        case 'RELATED':
        case 'X-ABRELATEDNAMES':
          if (valuePart.isNotEmpty) relHints.add(valuePart);
      }
    }

    return results;
  }

  static String _unescape(String s) {
    return s
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\N', '\n')
        .replaceAll(r'\,', ',')
        .replaceAll(r'\;', ';')
        .replaceAll(r'\\', r'\');
  }
}
