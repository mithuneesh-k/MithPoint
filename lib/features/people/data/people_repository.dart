import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/services/mithdb_sync_service.dart';
import '../../../core/services/preferences_service.dart';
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

class PeopleRepository {
  PeopleRepository(this.db, {this.prefs, this.syncSvc});

  final AppDatabase db;
  final PreferencesService? prefs;
  final MithDbSyncService? syncSvc;
  static const _uuid = Uuid();

  /// Strip leading '#' characters so contact labels follow clean label naming.
  static String cleanLabelName(String raw) =>
      raw.trim().replaceFirst(RegExp(r'^#+\s*'), '').trim();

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
              final hay = [
                c.fullName,
                c.firstName,
                c.lastName,
                c.phoneticName,
                c.nickname,
                c.nicknamesJson,
                c.gender,
                c.nationality,
                c.language,
                c.phonesJson,
                c.emailsJson,
                c.addressesJson,
                c.socialLinksJson,
                c.organisation,
                c.jobTitle,
                c.school,
                c.college,
                c.department,
                c.rollNumber,
                c.hometown,
                c.birthday,
                c.howWeMet,
                c.firstMet,
                c.interests,
                c.career,
                c.strengths,
                c.weaknesses,
                c.valuesText,
                c.goals,
                c.favoriteTopics,
                c.dislikes,
                c.funFacts,
                c.customFieldsJson,
                c.notes,
                c.relationshipCategory,
                bondLevelLabel(c.relationshipStrength),
              ].join(' ').toLowerCase();
              if (!hay.contains(q)) {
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
    String firstName = '',
    String lastName = '',
    String phoneticName = '',
    List<String> nicknames = const [],
    String gender = '',
    String nationality = '',
    String language = '',
    String? photoPath,
    List<String> phones = const [],
    List<String> emails = const [],
    List<String> addresses = const [],
    Map<String, String> socialLinks = const {},
    String? birthday,
    String organisation = '',
    String jobTitle = '',
    String school = '',
    String college = '',
    String department = '',
    String rollNumber = '',
    String hometown = '',
    Map<String, String>? customFields,
    String relationshipCategory = '',
    String relationshipStrength = '',
    String howWeMet = '',
    String firstMet = '',
    String interests = '',
    String strengths = '',
    String weaknesses = '',
    String valuesText = '',
    String career = '',
    String goals = '',
    String favoriteTopics = '',
    String dislikes = '',
    String funFacts = '',
    String notes = '',
    String source = 'mithdb',
    List<String> tagIds = const [],
  }) async {
    final contactId = id ?? _uuid.v4();
    final now = DateTime.now().toUtc();
    final cleanPhones =
        phones.map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    final cleanEmails =
        emails.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final cleanAddresses =
        addresses.map((a) => a.trim()).where((a) => a.isNotEmpty).toList();
    final cleanNicknames =
        nicknames.map((n) => n.trim()).where((n) => n.isNotEmpty).toList();
    final primaryNickname =
        cleanNicknames.isNotEmpty ? cleanNicknames.first : '';

    await db.transaction(() async {
      if (id == null) {
        await db.into(db.contacts).insert(
              ContactsCompanion.insert(
                id: contactId,
                fullName: fullName.trim(),
                firstName: Value(firstName.trim()),
                lastName: Value(lastName.trim()),
                phoneticName: Value(phoneticName.trim()),
                nickname: Value(primaryNickname),
                nicknamesJson: Value(jsonEncode(cleanNicknames)),
                gender: Value(gender.trim()),
                nationality: Value(nationality.trim()),
                language: Value(language.trim()),
                photoPath: Value(photoPath),
                phonesJson: Value(jsonEncode(cleanPhones)),
                emailsJson: Value(jsonEncode(cleanEmails)),
                addressesJson: Value(jsonEncode(cleanAddresses)),
                socialLinksJson: Value(jsonEncode(socialLinks)),
                birthday: Value(birthday?.trim().isEmpty == true ? null : birthday),
                organisation: Value(organisation.trim()),
                jobTitle: Value(jobTitle.trim()),
                school: Value(school.trim()),
                college: Value(college.trim()),
                department: Value(department.trim()),
                rollNumber: Value(rollNumber.trim()),
                hometown: Value(hometown.trim()),
                customFieldsJson: Value(jsonEncode(customFields ?? const <String, String>{})),
                relationshipCategory: Value(relationshipCategory.trim()),
                relationshipStrength: Value(relationshipStrength.trim()),
                howWeMet: Value(howWeMet.trim()),
                firstMet: Value(firstMet.trim()),
                interests: Value(interests.trim()),
                strengths: Value(strengths.trim()),
                weaknesses: Value(weaknesses.trim()),
                valuesText: Value(valuesText.trim()),
                career: Value(career.trim()),
                goals: Value(goals.trim()),
                favoriteTopics: Value(favoriteTopics.trim()),
                dislikes: Value(dislikes.trim()),
                funFacts: Value(funFacts.trim()),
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
            firstName: Value(firstName.trim()),
            lastName: Value(lastName.trim()),
            phoneticName: Value(phoneticName.trim()),
            nickname: Value(primaryNickname),
            nicknamesJson: Value(jsonEncode(cleanNicknames)),
            gender: Value(gender.trim()),
            nationality: Value(nationality.trim()),
            language: Value(language.trim()),
            photoPath: Value(photoPath),
            phonesJson: Value(jsonEncode(cleanPhones)),
            emailsJson: Value(jsonEncode(cleanEmails)),
            addressesJson: Value(jsonEncode(cleanAddresses)),
            socialLinksJson: Value(jsonEncode(socialLinks)),
            birthday: Value(birthday?.trim().isEmpty == true ? null : birthday),
            organisation: Value(organisation.trim()),
            jobTitle: Value(jobTitle.trim()),
            school: Value(school.trim()),
            college: Value(college.trim()),
            department: Value(department.trim()),
            rollNumber: Value(rollNumber.trim()),
            hometown: Value(hometown.trim()),
            customFieldsJson: customFields != null
                ? Value(jsonEncode(customFields))
                : const Value.absent(),
            relationshipCategory: Value(relationshipCategory.trim()),
            relationshipStrength: Value(relationshipStrength.trim()),
            howWeMet: Value(howWeMet.trim()),
            firstMet: Value(firstMet.trim()),
            interests: Value(interests.trim()),
            strengths: Value(strengths.trim()),
            weaknesses: Value(weaknesses.trim()),
            valuesText: Value(valuesText.trim()),
            career: Value(career.trim()),
            goals: Value(goals.trim()),
            favoriteTopics: Value(favoriteTopics.trim()),
            dislikes: Value(dislikes.trim()),
            funFacts: Value(funFacts.trim()),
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

  /// Safe deletion: deletes contact inside MithDB and local SQLite cleanly.
  Future<void> deleteContactSafely(String id) async {
    await (db.delete(db.contacts)..where((c) => c.id.equals(id))).go();
  }

  static String normalizeBondLevel(String raw) {
    final v = raw.trim().toLowerCase();
    if (v == 'level_5' || v == '5' || v == 'inner_circle') return 'level_5';
    if (v == 'level_4' || v == '4' || v == 'strong') return 'level_4';
    if (v == 'level_3' || v == '3' || v == 'medium') return 'level_3';
    if (v == 'level_2' || v == '2' || v == 'weak') return 'level_2';
    if (v == 'level_1' || v == '1' || v == 'acquaintance') return 'level_1';
    return 'level_3';
  }

  static String bondLevelLabel(String raw) {
    return switch (normalizeBondLevel(raw)) {
      'level_5' => 'Level 5',
      'level_4' => 'Level 4',
      'level_3' => 'Level 3',
      'level_2' => 'Level 2',
      'level_1' => 'Level 1',
      _ => 'Level 3',
    };
  }

  Future<void> updateBondLevelBatch(List<String> ids, String level) async {
    if (ids.isEmpty) return;
    final norm = normalizeBondLevel(level);
    await (db.update(db.contacts)..where((c) => c.id.isIn(ids))).write(
      ContactsCompanion(
        relationshipStrength: Value(norm),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> deleteContactsBatch(List<String> ids) async {
    if (ids.isEmpty) return;
    await db.transaction(() async {
      await (db.delete(db.contacts)..where((c) => c.id.isIn(ids))).go();
    });
  }

  // ---- Labels (Contact Tags) ----

  Stream<List<ContactTag>> watchAllTags() {
    return (db.select(db.contactTags)
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  Stream<List<({ContactTag tag, int contactCount})>> watchLabelsWithCounts() {
    return db
        .customSelect(
          'SELECT 1',
          readsFrom: {db.contactTags, db.contactTagLinks, db.contacts},
        )
        .watch()
        .asyncMap((_) async {
          final tags = await (db.select(db.contactTags)
                ..orderBy([(t) => OrderingTerm.asc(t.name)]))
              .get();
          final activeContacts = await (db.select(db.contacts)
                ..where((c) => c.isArchived.equals(false)))
              .get();
          final activeIds = activeContacts.map((c) => c.id).toSet();
          final links = await db.select(db.contactTagLinks).get();
          final counts = <String, int>{};
          for (final l in links) {
            if (!activeIds.contains(l.contactId)) continue;
            counts[l.tagId] = (counts[l.tagId] ?? 0) + 1;
          }
          return tags
              .map((t) => (tag: t, contactCount: counts[t.id] ?? 0))
              .toList();
        });
  }

  Future<String> getOrCreateTag(String name) async {
    final clean = cleanLabelName(name);
    if (clean.isEmpty) {
      throw ArgumentError('Label name cannot be empty.');
    }
    final all = await db.select(db.contactTags).get();
    final existing = all
        .where((t) => cleanLabelName(t.name).toLowerCase() == clean.toLowerCase())
        .firstOrNull;
    if (existing != null) return existing.id;
    final id = _uuid.v4();
    await db.into(db.contactTags).insert(
          ContactTagsCompanion.insert(
            id: id,
            name: clean,
            createdAt: DateTime.now().toUtc(),
          ),
        );
    return id;
  }

  Future<void> renameTag(String id, String newName) async {
    final clean = cleanLabelName(newName);
    if (clean.isEmpty) return;
    await (db.update(db.contactTags)..where((t) => t.id.equals(id))).write(
      ContactTagsCompanion(
        name: Value(clean),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> deleteTag(String id) async {
    await (db.delete(db.contactTags)..where((t) => t.id.equals(id))).go();
  }

  Future<int> deleteUnusedTags() async {
    final tags = await db.select(db.contactTags).get();
    final activeContacts = await db.select(db.contacts).get();
    final activeIds = activeContacts.map((c) => c.id).toSet();
    final links = await db.select(db.contactTagLinks).get();
    final usedTagIds = links
        .where((l) => activeIds.contains(l.contactId))
        .map((l) => l.tagId)
        .toSet();
    final unusedIds =
        tags.where((t) => !usedTagIds.contains(t.id)).map((t) => t.id).toList();
    if (unusedIds.isEmpty) return 0;
    await (db.delete(db.contactTags)..where((t) => t.id.isIn(unusedIds))).go();
    return unusedIds.length;
  }

  Future<List<ContactTag>> getTagsForContact(String contactId) async {
    final links = await (db.select(db.contactTagLinks)
          ..where((l) => l.contactId.equals(contactId)))
        .get();
    if (links.isEmpty) return const [];
    final ids = links.map((l) => l.tagId).toList();
    return (db.select(db.contactTags)..where((t) => t.id.isIn(ids))).get();
  }

  // ---- Directional Relationships ----

  Future<void> addRelationship({
    required String fromContactId,
    required String toContactId,
    required String relationshipLabel,
  }) async {
    if (fromContactId == toContactId) return;
    await db.into(db.contactRelationships).insert(
          ContactRelationshipsCompanion.insert(
            id: _uuid.v4(),
            fromContactId: fromContactId,
            toContactId: toContactId,
            relationshipLabel: relationshipLabel.trim(),
            createdAt: DateTime.now().toUtc(),
          ),
        );
  }

  Future<void> updateRelationship(String id, String newLabel) async {
    await (db.update(db.contactRelationships)..where((r) => r.id.equals(id)))
        .write(
      ContactRelationshipsCompanion(
          relationshipLabel: Value(newLabel.trim())),
    );
  }

  Future<void> deleteRelationship(String id) async {
    await (db.delete(db.contactRelationships)..where((r) => r.id.equals(id)))
        .go();
  }

  // ---- CRM Interactions & Follow-ups ----

  Stream<List<PersonInteraction>> watchInteractionsForContact(String contactId) {
    return (db.select(db.personInteractions)
          ..where((i) => i.contactId.equals(contactId))
          ..orderBy([(i) => OrderingTerm.desc(i.occurredAt)]))
        .watch();
  }

  Future<void> addInteraction({
    required String contactId,
    required String interactionType,
    required DateTime occurredAt,
    required String dateKey,
    required String description,
    String? journalEntryId,
    String? calendarEventId,
  }) async {
    final now = DateTime.now().toUtc();
    await db.into(db.personInteractions).insert(
          PersonInteractionsCompanion.insert(
            id: _uuid.v4(),
            contactId: contactId,
            interactionType: Value(interactionType),
            occurredAt: occurredAt.toUtc(),
            dateKey: dateKey,
            description: Value(description.trim()),
            journalEntryId: Value(journalEntryId),
            calendarEventId: Value(calendarEventId),
            createdAt: now,
            updatedAt: Value(now),
          ),
        );
    await (db.update(db.contacts)..where((c) => c.id.equals(contactId))).write(
      ContactsCompanion(
        lastContacted: Value(occurredAt.toUtc()),
        updatedAt: Value(now),
      ),
    );
  }

  Stream<List<PersonFollowup>> watchFollowupsForContact(String contactId) {
    return (db.select(db.personFollowups)
          ..where((f) => f.contactId.equals(contactId))
          ..orderBy([(f) => OrderingTerm.asc(f.dueDate)]))
        .watch();
  }

  Future<void> addFollowup({
    required String contactId,
    required DateTime dueDate,
    required String note,
  }) async {
    final now = DateTime.now().toUtc();
    await db.into(db.personFollowups).insert(
          PersonFollowupsCompanion.insert(
            id: _uuid.v4(),
            contactId: contactId,
            dueDate: dueDate.toUtc(),
            note: Value(note.trim()),
            createdAt: now,
            updatedAt: Value(now),
          ),
        );
  }

  Future<void> toggleFollowup(PersonFollowup f) async {
    await (db.update(db.personFollowups)..where((r) => r.id.equals(f.id))).write(
      PersonFollowupsCompanion(
        isCompleted: Value(!f.isCompleted),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  // ---- Journal Contact Linking & Name Recognition ----

  Stream<List<Contact>> watchContactsForJournalDate(String dateKey) {
    return db
        .customSelect(
          'SELECT 1',
          readsFrom: {db.journalContactLinks, db.contacts},
        )
        .watch()
        .asyncMap((_) async {
          final links = await (db.select(db.journalContactLinks)
                ..where((l) => l.dateKey.equals(dateKey)))
              .get();
          if (links.isEmpty) return const [];
          final ids = links.map((l) => l.contactId).toList();
          return (db.select(db.contacts)
                ..where((c) => c.id.isIn(ids) & c.isArchived.equals(false)))
              .get();
        });
  }

  Future<void> linkContactToJournalDate(String dateKey, String contactId) async {
    await db.into(db.journalContactLinks).insert(
          JournalContactLinksCompanion.insert(
            id: _uuid.v4(),
            dateKey: dateKey,
            contactId: contactId,
            createdAt: DateTime.now().toUtc(),
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }

  Future<void> unlinkContactFromJournalDate(
      String dateKey, String contactId) async {
    await (db.delete(db.journalContactLinks)
          ..where((l) =>
              l.dateKey.equals(dateKey) & l.contactId.equals(contactId)))
        .go();
  }

  /// Lightweight deterministic name matcher for Journal "Today" text.
  /// Matches whole words against contact fullName or first name (>= 3 chars),
  /// excluding already-linked or dismissed contact IDs.
  Future<List<Contact>> findNameSuggestions({
    required String text,
    required Set<String> excludeContactIds,
  }) async {
    final trimmed = text.trim();
    if (trimmed.length < 3) return const [];
    final contacts = await getAllActiveContacts();
    final lowerText = trimmed.toLowerCase();
    final matches = <Contact>[];

    for (final c in contacts) {
      if (excludeContactIds.contains(c.id)) continue;
      final full = c.fullName.trim().toLowerCase();
      final first = full.split(RegExp(r'\s+')).first;
      final fullHit = full.length >= 3 &&
          RegExp(r'\b' + RegExp.escape(full) + r'\b').hasMatch(lowerText);
      final firstHit = first.length >= 3 &&
          RegExp(r'\b' + RegExp.escape(first) + r'\b').hasMatch(lowerText);
      if (fullHit || firstHit) {
        matches.add(c);
      }
    }
    return matches;
  }

  // ---- VCF / vCard Import ----

  Future<List<VcfImportPreviewItem>> buildVcfPreview(
      List<ParsedVcfContact> parsed) async {
    final existing = await getAllActiveContacts();
    final previews = <VcfImportPreviewItem>[];

    for (final p in parsed) {
      Contact? dup;
      final pPhones = p.phones.map(_digitsOnly).where((s) => s.length >= 7).toSet();
      final pEmails = p.emails.map((e) => e.toLowerCase()).toSet();
      final pName = p.fullName.trim().toLowerCase();

      for (final c in existing) {
        final cPhones = decodeStringList(c.phonesJson)
            .map(_digitsOnly)
            .where((s) => s.length >= 7)
            .toSet();
        final cEmails =
            decodeStringList(c.emailsJson).map((e) => e.toLowerCase()).toSet();
        if (pPhones.intersection(cPhones).isNotEmpty ||
            pEmails.intersection(cEmails).isNotEmpty ||
            (pName.isNotEmpty && c.fullName.trim().toLowerCase() == pName)) {
          dup = c;
          break;
        }
      }

      previews.add(VcfImportPreviewItem(
        parsed: p,
        existingDuplicate: dup,
        resolution: dup == null
            ? DuplicateResolution.importAsNew
            : DuplicateResolution.skip,
      ));
    }
    return previews;
  }

  Future<int> applyVcfImport(List<VcfImportPreviewItem> items) async {
    var count = 0;
    for (final item in items) {
      final p = item.parsed;
      if (item.existingDuplicate != null &&
          item.resolution == DuplicateResolution.skip) {
        continue;
      }

      final tagIds = <String>[];
      for (final t in p.tags) {
        tagIds.add(await getOrCreateTag(t));
      }

      if (item.existingDuplicate != null &&
          item.resolution == DuplicateResolution.merge) {
        final c = item.existingDuplicate!;
        final mergedPhones = {
          ...decodeStringList(c.phonesJson),
          ...p.phones,
        }.toList();
        final mergedEmails = {
          ...decodeStringList(c.emailsJson),
          ...p.emails,
        }.toList();
        final existingTags = (await getTagsForContact(c.id)).map((t) => t.id);
        final mergedNotes = [
          if (c.notes.isNotEmpty) c.notes,
          if (p.notes.isNotEmpty && !c.notes.contains(p.notes)) p.notes,
        ].join('\n');

        await saveContact(
          id: c.id,
          fullName: c.fullName,
          photoPath: c.photoPath,
          phones: mergedPhones,
          emails: mergedEmails,
          birthday: c.birthday ?? p.birthday,
          organisation:
              c.organisation.isNotEmpty ? c.organisation : p.organisation,
          jobTitle: c.jobTitle.isNotEmpty ? c.jobTitle : p.jobTitle,
          relationshipCategory: c.relationshipCategory,
          notes: mergedNotes,
          tagIds: {...existingTags, ...tagIds}.toList(),
        );
        count++;
      } else {
        final relNote = p.relationshipHints.isNotEmpty
            ? 'Imported relations: ${p.relationshipHints.join(', ')}'
            : '';
        final fullNotes = [
          if (p.notes.isNotEmpty) p.notes,
          if (relNote.isNotEmpty) relNote,
        ].join('\n');
        await saveContact(
          fullName: p.fullName,
          phones: p.phones,
          emails: p.emails,
          birthday: p.birthday,
          organisation: p.organisation,
          jobTitle: p.jobTitle,
          notes: fullNotes,
          source: 'vcf',
          tagIds: tagIds,
        );
        count++;
      }
    }
    return count;
  }

  // ---- Unified Contact Profile History ----

  Stream<ContactProfileData?> watchContactProfile(String contactId) {
    return db
        .customSelect(
          'SELECT 1',
          readsFrom: {
            db.contacts,
            db.contactTags,
            db.contactTagLinks,
            db.contactRelationships,
            db.journalContactLinks,
            db.journalEntries,
            db.transactions,
            db.calendarEvents,
          },
        )
        .watch()
        .asyncMap((_) => getContactProfile(contactId));
  }

  Future<ContactProfileData?> getContactProfile(String contactId) async {
    final contact = await (db.select(db.contacts)
          ..where((c) => c.id.equals(contactId)))
        .getSingleOrNull();
    if (contact == null) return null;

    final tags = await getTagsForContact(contactId);

    // Relationships (outgoing and incoming)
    final relRows = await (db.select(db.contactRelationships)
          ..where((r) =>
              r.fromContactId.equals(contactId) |
              r.toContactId.equals(contactId)))
        .get();
    final otherIds = relRows
        .map((r) =>
            r.fromContactId == contactId ? r.toContactId : r.fromContactId)
        .toSet()
        .toList();
    final otherMap = <String, Contact>{};
    if (otherIds.isNotEmpty) {
      for (final c in await (db.select(db.contacts)
            ..where((c) => c.id.isIn(otherIds)))
          .get()) {
        otherMap[c.id] = c;
      }
    }
    final relationships = <ContactRelationshipView>[];
    for (final r in relRows) {
      final isOut = r.fromContactId == contactId;
      final other = otherMap[isOut ? r.toContactId : r.fromContactId];
      if (other != null) {
        relationships.add(ContactRelationshipView(
          relationship: r,
          otherContact: other,
          isOutgoing: isOut,
        ));
      }
    }

    // Interactions
    final interactions = <ContactInteractionItem>[];

    // 1. Journal links
    final jLinks = await (db.select(db.journalContactLinks)
          ..where((l) => l.contactId.equals(contactId)))
        .get();
    if (jLinks.isNotEmpty) {
      final dks = jLinks.map((l) => l.dateKey).toList();
      final entries = await (db.select(db.journalEntries)
            ..where((e) => e.dateKey.isIn(dks)))
          .get();
      final entryByDate = {for (final e in entries) e.dateKey: e};
      for (final l in jLinks) {
        final e = entryByDate[l.dateKey];
        final preview = (e?.contentMarkdown.trim().isNotEmpty == true)
            ? e!.contentMarkdown.trim().replaceAll('\n', ' ')
            : 'Mentioned in Daily Journal';
        interactions.add(ContactInteractionItem(
          module: 'Journal',
          dateKey: l.dateKey,
          occurredAt: e?.updatedAt ?? l.createdAt,
          title: preview,
          subtitle: '${l.dateKey} • Journal',
          referenceId: l.dateKey,
        ));
      }
    }

    // 2. Finance transactions
    final txs = await (db.select(db.transactions)
          ..where((t) => t.contactId.equals(contactId))
          ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
        .get();
    var totalPaid = 0;
    var totalReceived = 0;
    var netLent = 0;
    var netBorrowed = 0;
    var hasLoans = false;

    for (final tx in txs) {
      if (tx.type == 'expense') totalPaid += tx.amountMinor;
      if (tx.type == 'income') totalReceived += tx.amountMinor;
      switch (tx.loanDirection) {
        case 'lent':
          hasLoans = true;
          netLent += tx.amountMinor;
        case 'repayment_received':
          hasLoans = true;
          netLent -= tx.amountMinor;
        case 'borrowed':
          hasLoans = true;
          netBorrowed += tx.amountMinor;
        case 'repayment_paid':
          hasLoans = true;
          netBorrowed -= tx.amountMinor;
      }

      final prefix = tx.type == 'expense' ? 'Paid' : 'Received';
      interactions.add(ContactInteractionItem(
        module: 'Finance',
        dateKey: tx.dateKey,
        occurredAt: tx.occurredAt,
        title: '$prefix ₹${(tx.amountMinor / 100).toStringAsFixed(0)} — ${tx.title}',
        subtitle: '${tx.dateKey} • Finance',
        referenceId: tx.id,
      ));
    }

    // 3. Calendar events matched by email
    final contactEmails =
        decodeStringList(contact.emailsJson).map((e) => e.toLowerCase()).toSet();
    if (contactEmails.isNotEmpty) {
      final calEvents = await db.select(db.calendarEvents).get();
      for (final cal in calEvents) {
        final attendees = decodeAttendees(cal.attendeesJson);
        final matched = attendees.any((a) => contactEmails.contains(a.toLowerCase()));
        if (matched) {
          interactions.add(ContactInteractionItem(
            module: 'Calendar',
            dateKey: cal.dateKey,
            occurredAt: cal.startTime,
            title: cal.title,
            subtitle: '${cal.dateKey} • Calendar',
            referenceId: cal.id,
          ));
        }
      }
    }

    interactions.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));

    final sortedKeys = interactions.map((i) => i.dateKey).toList()..sort();
    return ContactProfileData(
      contact: contact,
      tags: tags,
      relationships: relationships,
      interactions: interactions,
      financialSummary: ContactFinancialSummary(
        totalPaidMinor: totalPaid,
        totalReceivedMinor: totalReceived,
        netLoanLentMinor: netLent,
        netLoanBorrowedMinor: netBorrowed,
        hasTransactions: txs.isNotEmpty,
        hasLoans: hasLoans,
      ),
      transactions: txs,
      firstInteractionDateKey:
          sortedKeys.isNotEmpty ? sortedKeys.first : null,
      lastInteractionDateKey: sortedKeys.isNotEmpty ? sortedKeys.last : null,
    );
  }

  static List<String> decodeStringList(String jsonStr) {
    try {
      final list = jsonDecode(jsonStr);
      if (list is List) {
        return list
            .map((e) => e is Map
                ? (e['value'] ?? e['number'] ?? e['email'] ?? e['address'] ?? '')
                    .toString()
                    .trim()
                : e.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  static List<({String label, String value})> decodeLabeledEntries(
    String jsonStr,
    String defaultLabel,
  ) {
    try {
      final list = jsonDecode(jsonStr);
      if (list is List) {
        final out = <({String label, String value})>[];
        for (final item in list) {
          if (item is Map) {
            final v = (item['value'] ??
                    item['number'] ??
                    item['email'] ??
                    item['address'] ??
                    '')
                .toString()
                .trim();
            final l = (item['label'] ?? defaultLabel).toString().trim();
            if (v.isNotEmpty) {
              out.add((label: l.isEmpty ? defaultLabel : l, value: v));
            }
          } else {
            final v = item.toString().trim();
            if (v.isNotEmpty) out.add((label: defaultLabel, value: v));
          }
        }
        return out;
      }
    } catch (_) {}
    return const [];
  }

  static Map<String, String> decodeCustomFields(String jsonStr) {
    if (jsonStr.trim().isEmpty || jsonStr.trim() == '{}') return const {};
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is Map) {
        final out = <String, String>{};
        decoded.forEach((k, v) {
          final key = k.toString().trim();
          final val = (v ?? '').toString().trim();
          if (key.isNotEmpty && val.isNotEmpty) out[key] = val;
        });
        return out;
      }
    } catch (_) {}
    return const {};
  }

  static List<String> decodeAttendees(String jsonStr) {
    try {
      final list = jsonDecode(jsonStr);
      if (list is List) {
        return list
            .map((e) => e is Map ? (e['email']?.toString() ?? '') : e.toString())
            .where((s) => s.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  static String _digitsOnly(String s) => s.replaceAll(RegExp(r'\D'), '');

  static String _normName(String raw) =>
      raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

  static String _phoneTail(String raw) {
    final d = _digitsOnly(raw);
    if (d.length < 7) return '';
    return d.length > 10 ? d.substring(d.length - 10) : d;
  }

  int _scoreSurvivor(Contact c) {
    var rich = 0;
    for (final s in [
      c.notes, c.howWeMet, c.firstMet, c.interests, c.birthday ?? '',
      c.relationshipCategory, c.school, c.college, c.organisation,
      c.strengths, c.funFacts, c.valuesText, c.career,
    ]) {
      if (s.trim().isNotEmpty) rich++;
    }
    final hasPhone = decodeStringList(c.phonesJson).isNotEmpty ? 20 : 0;
    final notSlug = c.id.startsWith('person_') ? 0 : 10;
    return hasPhone + rich + notSlug;
  }

  /// Discover duplicate candidate pairs across ALL MithDB contacts.
  Future<List<Map<String, dynamic>>> findLocalDuplicatePairs() async {
    final active = await getAllActiveContacts();
    final pairs = <Map<String, dynamic>>[];
    final seen = <String>{};

    final phonesList = active
        .map((c) => decodeStringList(c.phonesJson)
            .map(_phoneTail)
            .where((p) => p.isNotEmpty)
            .toSet())
        .toList();
    final emailsList = active
        .map((c) => decodeStringList(c.emailsJson)
            .map((e) => e.trim().toLowerCase())
            .where((e) => e.contains('@'))
            .toSet())
        .toList();
    final namesList = active.map((c) => _normName(c.fullName)).toList();
    final nicksList = active.map((c) => _normName(c.nickname)).toList();

    for (var i = 0; i < active.length; i++) {
      for (var j = i + 1; j < active.length; j++) {
        final a = active[i];
        final b = active[j];
        final aPh = phonesList[i];
        final bPh = phonesList[j];
        final aEm = emailsList[i];
        final bEm = emailsList[j];
        final aNm = namesList[i];
        final bNm = namesList[j];

        final phoneMatch = aPh.isNotEmpty && aPh.intersection(bPh).isNotEmpty;
        final emailMatch = aEm.isNotEmpty && aEm.intersection(bEm).isNotEmpty;
        final conflictingPhones =
            aPh.isNotEmpty && bPh.isNotEmpty && aPh.intersection(bPh).isEmpty;
        final exactName = !conflictingPhones && aNm.isNotEmpty && aNm == bNm;

        String? reason;
        var confident = false;
        if (phoneMatch) {
          reason = 'Same phone number';
          confident = true;
        } else if (emailMatch) {
          reason = 'Same email address';
          confident = true;
        } else if (exactName) {
          reason = 'Same full name';
          confident = true;
        } else if (!conflictingPhones && aNm.isNotEmpty && bNm.isNotEmpty) {
          if (prefs?.isContactMergePairDismissed(a.id, b.id) == true) continue;
          final aTok = aNm.split(' ').first;
          final bTok = bNm.split(' ').first;
          final tokMatch = aTok.length >= 4 && aTok == bTok;
          final nickMatch =
              (nicksList[i].length >= 4 && bNm.contains(nicksList[i])) ||
              (nicksList[j].length >= 4 && aNm.contains(nicksList[j]));
          final subMatch = aNm.length >= 5 &&
              bNm.length >= 5 &&
              (aNm.contains(bNm) || bNm.contains(aNm));
          if (nickMatch) {
            reason = 'Nickname match';
          } else if (tokMatch || subMatch) {
            reason = 'Similar name';
          }
        }

        if (reason == null) continue;
        final target = _scoreSurvivor(b) >= _scoreSurvivor(a) ? b : a;
        final source = target.id == b.id ? a : b;
        final key = '${source.id}::${target.id}';
        if (!seen.add(key)) continue;

        pairs.add({
          'source_id': source.id,
          'source_name': source.fullName,
          'source_notes': source.notes,
          'target_id': target.id,
          'target_name': target.fullName,
          'target_phones': decodeStringList(target.phonesJson),
          'reason': reason,
          'confident': confident,
        });
      }
    }
    return pairs;
  }

  /// Quietly merge confident exact local duplicates so one contact never appears twice.
  Future<int> autoMergeExactLocalDuplicates([MithDbSyncService? overrideSync]) async {
    final effSync = overrideSync ?? syncSvc;
    final pairs = await findLocalDuplicatePairs();
    var merged = 0;
    final gone = <String>{};
    for (final p in pairs.where((e) => e['confident'] == true)) {
      final srcId = '${p['source_id']}';
      final tgtId = '${p['target_id']}';
      if (gone.contains(srcId) || gone.contains(tgtId)) continue;
      if (effSync != null) {
        await mergeContactsEverywhere(effSync, srcId, tgtId);
      } else {
        await mergeContactsLocally(srcId, tgtId);
      }
      gone.add(srcId);
      merged++;
    }
    return merged;
  }

  /// Offline-safe merge of `sourceId` CRM fields & child links into `targetId`.
  Future<void> mergeContactsLocally(String sourceId, String targetId) async {
    if (sourceId == targetId) return;
    final src = await (db.select(db.contacts)
          ..where((c) => c.id.equals(sourceId)))
        .getSingleOrNull();
    final tgt = await (db.select(db.contacts)
          ..where((c) => c.id.equals(targetId)))
        .getSingleOrNull();
    if (src == null || tgt == null) return;

    String pickStr(String t, String s) =>
        t.trim().isNotEmpty ? t.trim() : s.trim();

    final tPhones = decodeStringList(tgt.phonesJson);
    final sPhones = decodeStringList(src.phonesJson);
    final mergedPhones = {...tPhones, ...sPhones}.toList();

    final tEmails = decodeStringList(tgt.emailsJson);
    final sEmails = decodeStringList(src.emailsJson);
    final mergedEmails = {...tEmails, ...sEmails}.toList();

    final tAddrs = decodeStringList(tgt.addressesJson);
    final sAddrs = decodeStringList(src.addressesJson);
    final mergedAddrs = {...tAddrs, ...sAddrs}.toList();

    final tNicks = decodeStringList(tgt.nicknamesJson);
    final sNicks = decodeStringList(src.nicknamesJson);
    final mergedNicks = {...tNicks, ...sNicks}.toList();

    final mergedNotes = () {
      final tn = tgt.notes.trim();
      final sn = src.notes.trim();
      if (sn.isEmpty || tn.contains(sn)) return tn;
      return tn.isEmpty ? sn : '$tn\n\n$sn';
    }();
    final mergedCustomFields = <String, String>{
      ...decodeCustomFields(src.customFieldsJson),
      ...decodeCustomFields(tgt.customFieldsJson),
    };

    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      await (db.update(db.contacts)..where((c) => c.id.equals(targetId))).write(
        ContactsCompanion(
          firstName: Value(pickStr(tgt.firstName, src.firstName)),
          lastName: Value(pickStr(tgt.lastName, src.lastName)),
          phoneticName: Value(pickStr(tgt.phoneticName, src.phoneticName)),
          nickname: Value(pickStr(tgt.nickname, src.nickname)),
          nicknamesJson: Value(jsonEncode(mergedNicks)),
          gender: Value(pickStr(tgt.gender, src.gender)),
          nationality: Value(pickStr(tgt.nationality, src.nationality)),
          language: Value(pickStr(tgt.language, src.language)),
          photoPath: Value(tgt.photoPath ?? src.photoPath),
          phonesJson: Value(jsonEncode(mergedPhones)),
          emailsJson: Value(jsonEncode(mergedEmails)),
          addressesJson: Value(jsonEncode(mergedAddrs)),
          birthday: Value(tgt.birthday ?? src.birthday),
          organisation: Value(pickStr(tgt.organisation, src.organisation)),
          jobTitle: Value(pickStr(tgt.jobTitle, src.jobTitle)),
          school: Value(pickStr(tgt.school, src.school)),
          college: Value(pickStr(tgt.college, src.college)),
          department: Value(pickStr(tgt.department, src.department)),
          rollNumber: Value(pickStr(tgt.rollNumber, src.rollNumber)),
          hometown: Value(pickStr(tgt.hometown, src.hometown)),
          customFieldsJson: Value(jsonEncode(mergedCustomFields)),
          relationshipCategory: Value(
              pickStr(tgt.relationshipCategory, src.relationshipCategory)),
          relationshipStrength: Value(
              pickStr(tgt.relationshipStrength, src.relationshipStrength)),
          howWeMet: Value(pickStr(tgt.howWeMet, src.howWeMet)),
          firstMet: Value(pickStr(tgt.firstMet, src.firstMet)),
          interests: Value(pickStr(tgt.interests, src.interests)),
          strengths: Value(pickStr(tgt.strengths, src.strengths)),
          weaknesses: Value(pickStr(tgt.weaknesses, src.weaknesses)),
          valuesText: Value(pickStr(tgt.valuesText, src.valuesText)),
          career: Value(pickStr(tgt.career, src.career)),
          goals: Value(pickStr(tgt.goals, src.goals)),
          favoriteTopics:
              Value(pickStr(tgt.favoriteTopics, src.favoriteTopics)),
          dislikes: Value(pickStr(tgt.dislikes, src.dislikes)),
          funFacts: Value(pickStr(tgt.funFacts, src.funFacts)),
          notes: Value(mergedNotes),
          googleResourceName: Value(
            (tgt.googleResourceName ?? '').trim().isNotEmpty
                ? tgt.googleResourceName
                : src.googleResourceName,
          ),
          source: const Value('mithdb'),
          updatedAt: Value(now),
        ),
      );

      // Re-link child rows safely
      final srcTagLinks = await (db.select(db.contactTagLinks)
            ..where((l) => l.contactId.equals(sourceId)))
          .get();
      for (final l in srcTagLinks) {
        await db.into(db.contactTagLinks).insert(
              ContactTagLinksCompanion.insert(
                contactId: targetId,
                tagId: l.tagId,
              ),
              mode: InsertMode.insertOrIgnore,
            );
      }
      await (db.delete(db.contactTagLinks)
            ..where((l) => l.contactId.equals(sourceId)))
          .go();

      await (db.update(db.personInteractions)
            ..where((p) => p.contactId.equals(sourceId)))
          .write(PersonInteractionsCompanion(contactId: Value(targetId)));
      await (db.update(db.personFollowups)
            ..where((p) => p.contactId.equals(sourceId)))
          .write(PersonFollowupsCompanion(contactId: Value(targetId)));
      await (db.update(db.transactions)
            ..where((t) => t.contactId.equals(sourceId)))
          .write(TransactionsCompanion(contactId: Value(targetId)));

      await (db.delete(db.contacts)..where((c) => c.id.equals(sourceId)))
          .go();
    });
  }

  /// Fetch duplicate report from central MithDB API (falling back to local detection offline).
  Future<Map<String, dynamic>> fetchDuplicatesReport(
    MithDbSyncService syncSvc,
  ) async {
    final base = syncSvc.baseUrl;
    final jwt = await syncSvc.readJwt();
    if (base.isNotEmpty && jwt != null) {
      try {
        final resp = await http
            .get(
              Uri.parse('$base/api/v1/contacts/duplicates'),
              headers: {'Authorization': 'Bearer $jwt'},
            )
            .timeout(const Duration(seconds: 20));
        if (resp.statusCode == 200) {
          return jsonDecode(resp.body) as Map<String, dynamic>;
        }
      } catch (_) {}
    }
    final local = await findLocalDuplicatePairs();
    return {
      'confident_pairs': local.where((p) => p['confident'] == true).toList(),
      'uncertain_pairs': local.where((p) => p['confident'] != true).toList(),
      'offline_fallback': true,
    };
  }

  /// Run automatic confident duplicate merging on MithDB & locally.
  Future<int> runAutoDedupeObsidianContacts(MithDbSyncService syncSvc) async {
    final base = syncSvc.baseUrl;
    final jwt = await syncSvc.readJwt();
    if (base.isNotEmpty && jwt != null) {
      try {
        final resp = await http
            .post(
              Uri.parse('$base/api/v1/contacts/dedupe'),
              headers: {'Authorization': 'Bearer $jwt'},
            )
            .timeout(const Duration(seconds: 30));
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body) as Map<String, dynamic>;
          final merged = (data['merged_count'] as num?)?.toInt() ?? 0;
          await syncSvc.syncNow(force: true);
          return merged;
        }
      } catch (_) {}
    }
    return autoMergeExactLocalDuplicates(syncSvc);
  }

  /// Merge a duplicate contact into a surviving canonical contact on MithDB & locally.
  Future<void> mergeContactsEverywhere(
    MithDbSyncService syncSvc,
    String sourceId,
    String targetId,
  ) async {
    final base = syncSvc.baseUrl;
    final jwt = await syncSvc.readJwt();
    await mergeContactsLocally(sourceId, targetId);
    if (base.isNotEmpty && jwt != null) {
      try {
        await http
            .post(
              Uri.parse('$base/api/v1/contacts/merge'),
              headers: {
                'Authorization': 'Bearer $jwt',
                'Content-Type': 'application/json',
              },
              body: jsonEncode({'source_id': sourceId, 'target_id': targetId}),
            )
            .timeout(const Duration(seconds: 20));
        await syncSvc.syncNow(force: true);
      } catch (_) {}
    }
  }
}
