import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiko/core/db/database.dart';
import 'package:kiko/core/db/leads_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late LeadsRepository repo;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = LeadsRepository(db);

    // Seed a lead for search testing
    await repo.createLead(
      name: 'Abebe Bikila',
      businessType: 'Athletics & Sports PLC',
      notes: 'Olympic gold medalist runner in Rome (1960) and Tokyo (1964) 😀 🔥',
      phones: [(e164: '+251911223344', label: 'Primary', isPrimary: true)],
    );
    await repo.createLead(
      name: 'ተገነ ቦጋለ',
      businessType: 'የቡና ንግድ',
      notes: 'የጥራት ቡና ላኪ',
      phones: [(e164: '+251922334455', label: 'Work', isPrimary: true)],
    );
  });

  tearDown(() async {
    await db.close();
  });

  group('Part 0: Search input sanitization and crash prevention', () {
    test('empty or whitespace-only query returns sensible results without crashing', () async {
      expect(await repo.searchLeads(''), isNotEmpty);
      expect(await repo.searchLeads('   '), isNotEmpty);
      expect(await repo.searchLeads('\t\n'), isNotEmpty);
    });

    test('quotes query never crashes and returns results', () async {
      expect(await repo.searchLeads('"'), isA<List>());
      expect(await repo.searchLeads('""'), isA<List>());
      expect(await repo.searchLeads('"""'), isA<List>());
      expect(await repo.searchLeads('"Abebe"'), isNotEmpty);
      expect(await repo.searchLeads('"Abebe'), isNotEmpty);
      expect(await repo.searchLeads('Abebe"'), isNotEmpty);
    });

    test('unbalanced parentheses query never crashes and returns results', () async {
      expect(await repo.searchLeads('('), isA<List>());
      expect(await repo.searchLeads(')'), isA<List>());
      expect(await repo.searchLeads('(()'), isA<List>());
      expect(await repo.searchLeads(')('), isA<List>());
      expect(await repo.searchLeads('(1960)'), isNotEmpty);
      expect(await repo.searchLeads('(1960'), isNotEmpty);
      expect(await repo.searchLeads('1960)'), isNotEmpty);
    });

    test('hyphen "-" query never crashes and returns results', () async {
      expect(await repo.searchLeads('-'), isA<List>());
      expect(await repo.searchLeads('--'), isA<List>());
      expect(await repo.searchLeads('-Abebe'), isA<List>());
      expect(await repo.searchLeads('Abebe-'), isNotEmpty);
    });

    test('asterisk "*" query never crashes and returns results', () async {
      expect(await repo.searchLeads('*'), isA<List>());
      expect(await repo.searchLeads('**'), isA<List>());
      expect(await repo.searchLeads('*Abebe*'), isA<List>());
    });

    test('colon ":" query never crashes and returns results', () async {
      expect(await repo.searchLeads(':'), isA<List>());
      expect(await repo.searchLeads('::'), isA<List>());
      expect(await repo.searchLeads('name:Abebe'), isA<List>());
      expect(await repo.searchLeads('unknown_col:foo'), isA<List>());
    });

    test('FTS5 boolean keywords AND, OR, NEAR never crash and return results', () async {
      expect(await repo.searchLeads('AND'), isA<List>());
      expect(await repo.searchLeads('OR'), isA<List>());
      expect(await repo.searchLeads('NEAR'), isA<List>());
      expect(await repo.searchLeads('NEAR/2'), isA<List>());
      expect(await repo.searchLeads('Abebe AND'), isA<List>());
      expect(await repo.searchLeads('AND Abebe'), isA<List>());
      expect(await repo.searchLeads('Abebe OR Bikila'), isNotEmpty);
      expect(await repo.searchLeads('Abebe NEAR Bikila'), isNotEmpty);
    });

    test('emoji query never crashes and returns results', () async {
      expect(await repo.searchLeads('😀'), isA<List>());
      expect(await repo.searchLeads('🔥'), isA<List>());
      expect(await repo.searchLeads('😀 🔥'), isA<List>());
      expect(await repo.searchLeads('Abebe 😀'), isNotEmpty);
      expect(await repo.searchLeads('🚀'), isA<List>());
    });

    test('Amharic query never crashes and returns results', () async {
      final res1 = await repo.searchLeads('ተገነ');
      expect(res1.map((l) => l.name), contains('ተገነ ቦጋለ'));

      final res2 = await repo.searchLeads('ቡና');
      expect(res2, isA<List>());

      final res3 = await repo.searchLeads('የቡና');
      expect(res3.map((l) => l.name), contains('ተገነ ቦጋለ'));
    });
  });
}
