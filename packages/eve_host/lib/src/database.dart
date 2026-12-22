import 'package:sqlite3/sqlite3.dart';

class HostDatabase {
  HostDatabase._(this.db);

  factory HostDatabase.open(String path) {
    final db = sqlite3.open(path);
    return HostDatabase._(db).._configure();
  }

  factory HostDatabase.inMemory() {
    final db = sqlite3.openInMemory();
    return HostDatabase._(db).._configure();
  }

  final Database db;

  void _configure() {
    db.execute('PRAGMA foreign_keys = ON');
    final mode = db.select('PRAGMA journal_mode = WAL');
    // WAL is unavailable for in-memory databases; the pragma is still safe.
    if (mode.isEmpty) {
      throw StateError('SQLite did not respond to journal_mode');
    }
    migrate();
  }

  int get schemaVersion =>
      (db.select('PRAGMA user_version').first.values.first as int?) ?? 0;

  void migrate() {
    final current = schemaVersion;
    if (current < 1) {
      db.execute('BEGIN IMMEDIATE');
      try {
        db.execute('''
        CREATE TABLE IF NOT EXISTS accounts (
          id TEXT PRIMARY KEY,
          created_at INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS characters (
          character_id INTEGER PRIMARY KEY,
          name TEXT NOT NULL,
          corporation_id INTEGER NOT NULL,
          roles_json TEXT NOT NULL DEFAULT '[]',
          roles_synced_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS account_characters (
          account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
          character_id INTEGER NOT NULL UNIQUE REFERENCES characters(character_id) ON DELETE CASCADE,
          linked_at INTEGER NOT NULL,
          PRIMARY KEY (account_id, character_id)
        );
        CREATE TABLE IF NOT EXISTS sessions (
          id TEXT PRIMARY KEY,
          account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
          active_character_id INTEGER NOT NULL REFERENCES characters(character_id),
          access_hash TEXT NOT NULL UNIQUE,
          refresh_hash TEXT NOT NULL UNIQUE,
          access_expires_at INTEGER NOT NULL,
          refresh_expires_at INTEGER NOT NULL,
          created_at INTEGER NOT NULL,
          revoked_at INTEGER,
          device_name TEXT
        );
        CREATE TABLE IF NOT EXISTS corporations (
          corporation_id INTEGER PRIMARY KEY,
          name TEXT NOT NULL,
          ticker TEXT NOT NULL,
          ceo_id INTEGER NOT NULL,
          created_at INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS workspaces (
          id TEXT PRIMARY KEY,
          corporation_id INTEGER NOT NULL UNIQUE REFERENCES corporations(corporation_id),
          name TEXT NOT NULL,
          created_at INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS workspace_memberships (
          workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
          account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
          is_admin INTEGER NOT NULL DEFAULT 0,
          joined_at INTEGER NOT NULL,
          PRIMARY KEY (workspace_id, account_id)
        );
        CREATE TABLE IF NOT EXISTS workspace_invites (
          id TEXT PRIMARY KEY,
          workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
          code_hash TEXT NOT NULL UNIQUE,
          is_admin INTEGER NOT NULL DEFAULT 0,
          created_by TEXT NOT NULL REFERENCES accounts(id),
          created_at INTEGER NOT NULL,
          expires_at INTEGER NOT NULL,
          redeemed_by TEXT REFERENCES accounts(id),
          redeemed_at INTEGER
        );
        CREATE TABLE IF NOT EXISTS permission_overrides (
          workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
          account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
          module TEXT NOT NULL,
          effect TEXT NOT NULL CHECK(effect IN ('allow', 'deny')),
          reason TEXT,
          updated_by TEXT NOT NULL REFERENCES accounts(id),
          updated_at INTEGER NOT NULL,
          PRIMARY KEY (workspace_id, account_id, module)
        );
        CREATE TABLE IF NOT EXISTS audit_logs (
          id TEXT PRIMARY KEY,
          workspace_id TEXT,
          account_id TEXT,
          action TEXT NOT NULL,
          target_type TEXT,
          target_id TEXT,
          metadata_json TEXT,
          created_at INTEGER NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_memberships_account
          ON workspace_memberships(account_id);
        CREATE INDEX IF NOT EXISTS idx_invites_workspace
          ON workspace_invites(workspace_id);
        CREATE INDEX IF NOT EXISTS idx_sessions_account
          ON sessions(account_id);
      ''');
        db.execute('PRAGMA user_version = 1');
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
    }

    if (current < 2) {
      db.execute('BEGIN IMMEDIATE');
      try {
        db.execute('''
          CREATE TABLE IF NOT EXISTS eve_authorizations (
            id TEXT PRIMARY KEY,
            workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
            account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
            character_id INTEGER NOT NULL REFERENCES characters(character_id),
            scopes_json TEXT NOT NULL,
            refresh_token_ciphertext TEXT NOT NULL,
            access_token_ciphertext TEXT,
            access_expires_at INTEGER,
            status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active', 'revoked')),
            last_refresh_at INTEGER,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            UNIQUE(workspace_id, character_id)
          );
          CREATE INDEX IF NOT EXISTS idx_authorizations_workspace
            ON eve_authorizations(workspace_id);
        ''');
        db.execute('PRAGMA user_version = 2');
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
    }

    if (current < 3) {
      db.execute('BEGIN IMMEDIATE');
      try {
        db.execute('''
          CREATE TABLE IF NOT EXISTS esi_sync_state (
            workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
            resource TEXT NOT NULL,
            pages_json TEXT,
            expires_at INTEGER,
            last_attempt_at INTEGER,
            last_success_at INTEGER,
            last_status TEXT,
            last_error_code TEXT,
            last_error_at INTEGER,
            last_error_message TEXT,
            PRIMARY KEY (workspace_id, resource)
          );
          CREATE TABLE IF NOT EXISTS members (
            workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
            character_id INTEGER NOT NULL,
            name TEXT,
            is_active INTEGER NOT NULL DEFAULT 1,
            first_seen_at INTEGER NOT NULL,
            last_seen_at INTEGER NOT NULL,
            PRIMARY KEY (workspace_id, character_id)
          );
          CREATE TABLE IF NOT EXISTS member_events (
            id TEXT PRIMARY KEY,
            workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
            character_id INTEGER NOT NULL,
            event_type TEXT NOT NULL,
            detected_at INTEGER NOT NULL,
            metadata_json TEXT
          );
          CREATE INDEX IF NOT EXISTS idx_member_events_workspace
            ON member_events(workspace_id, detected_at);
          CREATE TABLE IF NOT EXISTS assets (
            workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
            item_id INTEGER NOT NULL,
            type_id INTEGER NOT NULL,
            location_id INTEGER NOT NULL,
            location_flag TEXT NOT NULL,
            location_type TEXT NOT NULL,
            quantity INTEGER NOT NULL,
            is_singleton INTEGER NOT NULL,
            is_blueprint_copy INTEGER,
            synced_at INTEGER NOT NULL,
            PRIMARY KEY (workspace_id, item_id)
          );
          CREATE INDEX IF NOT EXISTS idx_assets_workspace_type
            ON assets(workspace_id, type_id);
          CREATE TABLE IF NOT EXISTS asset_events (
            id TEXT PRIMARY KEY,
            workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
            item_id INTEGER NOT NULL,
            type_id INTEGER,
            event_type TEXT NOT NULL,
            detected_at INTEGER NOT NULL,
            metadata_json TEXT
          );
          CREATE INDEX IF NOT EXISTS idx_asset_events_workspace
            ON asset_events(workspace_id, detected_at);
          CREATE TABLE IF NOT EXISTS wallet_balances (
            workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
            division INTEGER NOT NULL,
            balance TEXT NOT NULL,
            synced_at INTEGER NOT NULL,
            PRIMARY KEY (workspace_id, division)
          );
          CREATE TABLE IF NOT EXISTS structures (
            workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
            structure_id INTEGER NOT NULL,
            type_id INTEGER NOT NULL,
            system_id INTEGER NOT NULL,
            name TEXT,
            state TEXT NOT NULL,
            fuel_expires INTEGER,
            services_json TEXT,
            synced_at INTEGER NOT NULL,
            PRIMARY KEY (workspace_id, structure_id)
          );
        ''');
        db.execute('PRAGMA user_version = 3');
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
    }

    if (current < 4) {
      db.execute('BEGIN IMMEDIATE');
      try {
        db.execute('''
          CREATE TABLE IF NOT EXISTS universe_names (
            id INTEGER PRIMARY KEY,
            name TEXT,
            category TEXT,
            resolved_at INTEGER NOT NULL
          );
        ''');
        db.execute('PRAGMA user_version = 4');
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
    }

    if (current < 5) {
      db.execute('BEGIN IMMEDIATE');
      try {
        db.execute('''
          CREATE TABLE IF NOT EXISTS member_roles (
            workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
            character_id INTEGER NOT NULL,
            roles_json TEXT NOT NULL DEFAULT '[]',
            grantable_roles_json TEXT NOT NULL DEFAULT '[]',
            synced_at INTEGER NOT NULL,
            PRIMARY KEY (workspace_id, character_id)
          );
        ''');
        db.execute('PRAGMA user_version = 5');
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
    }

    if (current < 6) {
      db.execute('BEGIN IMMEDIATE');
      try {
        db.execute('''
          CREATE TABLE IF NOT EXISTS corporation_titles (
            workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
            title_id INTEGER NOT NULL,
            name TEXT NOT NULL,
            roles_json TEXT NOT NULL DEFAULT '[]',
            grantable_roles_json TEXT NOT NULL DEFAULT '[]',
            synced_at INTEGER NOT NULL,
            PRIMARY KEY (workspace_id, title_id)
          );
          CREATE TABLE IF NOT EXISTS member_titles (
            workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
            character_id INTEGER NOT NULL,
            titles_json TEXT NOT NULL DEFAULT '[]',
            synced_at INTEGER NOT NULL,
            PRIMARY KEY (workspace_id, character_id)
          );
          CREATE TABLE IF NOT EXISTS corporation_divisions (
            workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
            kind TEXT NOT NULL CHECK(kind IN ('hangar', 'wallet')),
            division INTEGER NOT NULL,
            name TEXT NOT NULL DEFAULT '',
            synced_at INTEGER NOT NULL,
            PRIMARY KEY (workspace_id, kind, division)
          );
        ''');
        db.execute('PRAGMA user_version = 6');
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
    }

    if (current < 7) {
      db.execute('BEGIN IMMEDIATE');
      try {
        db.execute('''
          CREATE TABLE IF NOT EXISTS price_quotes (
            type_id INTEGER PRIMARY KEY,
            buy_max REAL,
            sell_min REAL,
            buy_weighted_average REAL,
            sell_weighted_average REAL,
            source TEXT NOT NULL DEFAULT 'fuzzwork_jita',
            fetched_at INTEGER NOT NULL
          );
          CREATE INDEX IF NOT EXISTS idx_price_quotes_fetched_at
            ON price_quotes(fetched_at);
        ''');
        db.execute('PRAGMA user_version = 7');
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
    }

    if (current < 8) {
      db.execute('BEGIN IMMEDIATE');
      try {
        db.execute('''
          CREATE TABLE IF NOT EXISTS wallet_journal_entries (
            workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
            division INTEGER NOT NULL,
            entry_id INTEGER NOT NULL,
            date INTEGER NOT NULL,
            ref_type TEXT NOT NULL,
            reason TEXT,
            description TEXT NOT NULL,
            first_party_id INTEGER,
            second_party_id INTEGER,
            amount TEXT,
            balance TEXT,
            context_id INTEGER,
            context_id_type TEXT,
            tax TEXT,
            tax_receiver_id INTEGER,
            synced_at INTEGER NOT NULL,
            PRIMARY KEY (workspace_id, division, entry_id)
          );
          CREATE INDEX IF NOT EXISTS idx_wallet_journal_workspace_date
            ON wallet_journal_entries(workspace_id, date);
        ''');
        db.execute('PRAGMA user_version = 8');
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
    }

    if (current < 9) {
      db.execute('BEGIN IMMEDIATE');
      try {
        db.execute('''
          CREATE TABLE IF NOT EXISTS wallet_transactions (
            workspace_id TEXT NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
            division INTEGER NOT NULL,
            transaction_id INTEGER NOT NULL,
            date INTEGER NOT NULL,
            type_id INTEGER NOT NULL,
            quantity INTEGER NOT NULL,
            unit_price TEXT NOT NULL,
            client_id INTEGER NOT NULL,
            location_id INTEGER NOT NULL,
            is_buy INTEGER NOT NULL,
            journal_ref_id INTEGER NOT NULL,
            synced_at INTEGER NOT NULL,
            PRIMARY KEY (workspace_id, division, transaction_id)
          );
          CREATE INDEX IF NOT EXISTS idx_wallet_transactions_workspace_date
            ON wallet_transactions(workspace_id, date);
        ''');
        db.execute('PRAGMA user_version = 9');
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
    }

    if (current < 10) {
      db.execute('BEGIN IMMEDIATE');
      try {
        db.execute('''
          CREATE TABLE IF NOT EXISTS universe_stations (
            station_id INTEGER PRIMARY KEY,
            solar_system_id INTEGER NOT NULL,
            type_id INTEGER,
            resolved_at INTEGER NOT NULL
          );
          CREATE INDEX IF NOT EXISTS idx_universe_stations_system
            ON universe_stations(solar_system_id);
        ''');
        db.execute('PRAGMA user_version = 10');
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
    }
  }

  void close() => db.dispose();
}
