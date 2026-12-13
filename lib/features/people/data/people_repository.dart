import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/people/v1.dart' as people;
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import 'vcf_parser.dart';

enum DuplicateResolution { skip, merge, importAsNew }

class VcfImportPreviewItem {
  VcfImportPreviewItem({
    required this.parsed,
    this.existingDuplicate,
    this.resolution = DuplicateResolution.skip,
  });

  final ParsedVcfContact parsed;
  final Contact? existingDuplicate;
  DuplicateResolution resolution;
}

class ContactRelationshipView {
  const ContactRelationshipView({
    required this.relationship,
    required this.otherContact,
    required this.isOutgoing,
  });

  final ContactRelationship relationship;
  final Contact otherContact;
  final bool isOutgoing;
}

class ContactInteractionItem {
  const ContactInteractionItem({
    required this.module,
    required this.dateKey,
    required this.occurredAt,
    required this.title,
    required this.subtitle,
    required this.referenceId,
  });

  final String module; // Journal, Finance, Calendar
  final String dateKey;
  final DateTime occurredAt;
  final String title;
  final String subtitle;
  final String referenceId;
}

class ContactFinancialSummary {
  const ContactFinancialSummary({
    required this.totalPaidMinor,
    required this.totalReceivedMinor,
    required this.netLoanLentMinor,
    required this.netLoanBorrowedMinor,
    required this.hasTransactions,
    required this.hasLoans,
  });

  final int totalPaidMinor;
  final int totalReceivedMinor;
  final int netLoanLentMinor; // > 0 means they owe you
  final int netLoanBorrowedMinor; // > 0 means you owe them
  final bool hasTransactions;
  final bool hasLoans;
}

class ContactProfileData {
  const ContactProfileData({
    required this.contact,
    required this.tags,
    required this.relationships,
    required this.interactions,
    required this.financialSummary,
    required this.transactions,
    this.firstInteractionDateKey,
    this.lastInteractionDateKey,
  });

  final Contact contact;
  final List<ContactTag> tags;
  final List<ContactRelationshipView> relationships;
  final List<ContactInteractionItem> interactions;
  final ContactFinancialSummary financialSummary;
  final List<Transaction> transactions;
  final String? firstInteractionDateKey;
  final String? lastInteractionDateKey;
}

class _GooglePeopleAuthClient extends http.BaseClient {
  _GooglePeopleAuthClient(this._headers);
  final Map<String, String> _headers;
  final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _inner.send(request..headers.addAll(_headers));
  }
}

class PeopleRepository {
  PeopleRepository(this.db);

  final AppDatabase db;
  static const _uuid = Uuid();

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: const [people.PeopleServiceApi.contactsReadonlyScope],
  );

  // ---- Contacts CRUD ----

  Stream<List<Contact>> watchContacts({String? search, String? tagId}) {
    return db
        .customSelect(
          'SELECT 1',
          readsFrom: {db.contacts, db.contactTags, db.contactTagLinks},
        )
        .watch()
        .asyncMap((_) async {
          final all = await (db.select(db.contacts)
                ..where((c) => c.isArchived.equals(false))
                ..orderBy([(c) => OrderingTerm.asc(c.fullName)]))
              .get();

          Set<String>? allowedByTag;
          if (tagId != null) {
            final links = await (db.select(db.contactTagLinks)
                  ..where((l) => l.tagId.equals(tagId)))
                .get();
            allowedByTag = links.map((l) => l.contactId).toSet();
          }

          return all.where((c) {
            if (allowedByTag != null && !allowedByTag.contains(c.id)) {
              return false;
            }
            if (search != null && search.trim().isNotEmpty) {
              final q = search.trim().toLowerCase();
              if (!c.fullName.toLowerCase().contains(q) &&
                  !c.phonesJson.toLowerCase().contains(q) &&
                  !c.emailsJson.toLowerCase().contains(q) &&
                  !c.organisation.toLowerCase().contains(q) &&
                  !c.relationshipCategory.toLowerCase().contains(q)) {
                return false;
              }
            }
            return true;
          }).toList();
        });
  }

  Future<List<Contact>> getAllActiveContacts() {
    return (db.select(db.contacts)
          ..where((c) => c.isArchived.equals(false))
          ..orderBy([(c) => OrderingTerm.asc(c.fullName)]))
        .get();
  }

  Future<String> saveContact({
    String? id,
    required String fullName,
    String? photoPath,
    List<String> phones = const [],
    List<String> emails = const [],
    String? birthday,
    String organisation = '',
    String jobTitle = '',
    String relationshipCategory = '',
    String notes = '',
    String source = 'local',
    List<String> tagIds = const [],
  }) async {
    final contactId = id ?? _uuid.v4();
    final now = DateTime.now().toUtc();
    final cleanPhones =
        phones.map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    final cleanEmails =
        emails.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

    await db.transaction(() async {
      if (id == null) {
        await db.into(db.contacts).insert(
              ContactsCompanion.insert(
                id: contactId,
                fullName: fullName.trim(),
                photoPath: Value(photoPath),
                phonesJson: Value(jsonEncode(cleanPhones)),
                emailsJson: Value(jsonEncode(cleanEmails)),
                birthday: Value(birthday?.trim().isEmpty == true ? null : birthday),
                organisation: Value(organisation.trim()),
                jobTitle: Value(jobTitle.trim()),
                relationshipCategory: Value(relationshipCategory.trim()),
                notes: Value(notes.trim()),
                source: Value(source),
                createdAt: now,
                updatedAt: now,
              ),
            );
      } else {
        await (db.update(db.contacts)..where((c) => c.id.equals(id))).write(
          ContactsCompanion(
            fullName: Value(fullName.trim()),
            photoPath: Value(photoPath),
            phonesJson: Value(jsonEncode(cleanPhones)),
            emailsJson: Value(jsonEncode(cleanEmails)),
            birthday: Value(birthday?.trim().isEmpty == true ? null : birthday),
            organisation: Value(organisation.trim()),
            jobTitle: Value(jobTitle.trim()),
            relationshipCategory: Value(relationshipCategory.trim()),
            notes: Value(notes.trim()),
            updatedAt: Value(now),
          ),
        );
      }

      await (db.delete(db.contactTagLinks)
            ..where((l) => l.contactId.equals(contactId)))
          .go();
      for (final tagId in tagIds.toSet()) {
        await db.into(db.contactTagLinks).insert(
              ContactTagLinksCompanion.insert(
                contactId: contactId,
                tagId: tagId,
              ),
              mode: InsertMode.insertOrIgnore,
            );
      }
    });

    return contactId;
  }

  /// Safe deletion: archives or deletes contact without deleting transactions or journal entries.
  Future<void> deleteContactSafely(String id) async {
    await (db.delete(db.contacts)..where((c) => c.id.equals(id))).go();
  }

  // ---- Tags ----

  Stream<List<ContactTag>> watchAllTags() {
    return (db.select(db.contactTags)
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  Future<String> getOrCreateTag(String name) async {
    final clean = name.trim();
    final existing = await (db.select(db.contactTags)
          ..where((t) => t.name.equals(clean)))
        .getSingleOrNull();
    if (existing != null) return existing.id;
    final id = _uuid.v4();
    await db.into(db.contactTags).insert(
          ContactTagsCompanion.insert(
            id: id,
            name: clean,
            createdAt: DateTime.now().toUtc(),
