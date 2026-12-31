-- مبارياتي | المخطط الأول لقاعدة البيانات
-- كل المبالغ أعداد صحيحة بالفلس (1 د.ب = 1000 فلس). الفاصل بين الأوامر هو السطر --;;

CREATE TABLE app_meta (
  key   TEXT PRIMARY KEY NOT NULL,
  value TEXT NOT NULL
);
--;;
CREATE TABLE settings (
  key   TEXT PRIMARY KEY NOT NULL,
  value TEXT NOT NULL
);
--;;
CREATE TABLE competitions (
  id                  TEXT PRIMARY KEY NOT NULL,
  name                TEXT NOT NULL CHECK (length(trim(name)) > 0),
  kind                TEXT NOT NULL DEFAULT 'league' CHECK (kind IN ('league','cup','continental','friendly','other')),
  region              TEXT NOT NULL DEFAULT '',
  season              TEXT NOT NULL DEFAULT '',
  default_reward_fils INTEGER NOT NULL DEFAULT 0 CHECK (typeof(default_reward_fils) = 'integer' AND default_reward_fils >= 0),
  priority_rule       TEXT NOT NULL DEFAULT 'linked' CHECK (priority_rule IN ('linked','gulf')),
  archived            INTEGER NOT NULL DEFAULT 0 CHECK (archived IN (0,1)),
  sort_order          INTEGER NOT NULL DEFAULT 100,
  created_at          TEXT NOT NULL,
  updated_at          TEXT NOT NULL
);
--;;
CREATE TABLE clubs (
  id          TEXT PRIMARY KEY NOT NULL,
  name_ar     TEXT NOT NULL CHECK (length(trim(name_ar)) > 0),
  name_en     TEXT NOT NULL DEFAULT '',
  country     TEXT NOT NULL CHECK (length(trim(country)) > 0),
  name_key    TEXT NOT NULL,
  logo        BLOB,
  notes       TEXT NOT NULL DEFAULT '',
  is_custom   INTEGER NOT NULL DEFAULT 0 CHECK (is_custom IN (0,1)),
  archived    INTEGER NOT NULL DEFAULT 0 CHECK (archived IN (0,1)),
  merged_into TEXT REFERENCES clubs(id),
  created_at  TEXT NOT NULL,
  updated_at  TEXT NOT NULL,
  CHECK (merged_into IS NULL OR merged_into <> id)
);
--;;
CREATE INDEX idx_clubs_key ON clubs(name_key, country);
--;;
CREATE TABLE club_aliases (
  id        TEXT PRIMARY KEY NOT NULL,
  club_id   TEXT NOT NULL REFERENCES clubs(id) ON DELETE CASCADE,
  alias     TEXT NOT NULL CHECK (length(trim(alias)) > 0),
  alias_key TEXT NOT NULL,
  UNIQUE (club_id, alias_key)
);
--;;
-- انتماء النادي إلى بطولة أو دوري في موسم محدد (لا يُفترض استمراره في مواسم أخرى)
CREATE TABLE club_memberships (
  id             TEXT PRIMARY KEY NOT NULL,
  club_id        TEXT NOT NULL REFERENCES clubs(id) ON DELETE CASCADE,
  competition_id TEXT REFERENCES competitions(id) ON DELETE CASCADE,
  league_name    TEXT NOT NULL DEFAULT '',
  season         TEXT NOT NULL DEFAULT '',
  source         TEXT NOT NULL DEFAULT '',
  CHECK (competition_id IS NOT NULL OR length(league_name) > 0)
);
--;;
CREATE UNIQUE INDEX idx_membership_unique
  ON club_memberships(club_id, ifnull(competition_id,''), league_name, season);
--;;
CREATE TABLE matches (
  id                TEXT PRIMARY KEY NOT NULL,
  competition_id    TEXT NOT NULL REFERENCES competitions(id) ON DELETE RESTRICT,
  season            TEXT NOT NULL DEFAULT '',
  home_club_id      TEXT NOT NULL REFERENCES clubs(id) ON DELETE RESTRICT,
  away_club_id      TEXT NOT NULL REFERENCES clubs(id) ON DELETE RESTRICT,
  match_date        TEXT NOT NULL CHECK (match_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
  match_time        TEXT CHECK (match_time IS NULL OR match_time GLOB '[0-2][0-9]:[0-5][0-9]'),
  venue             TEXT NOT NULL DEFAULT '',
  reward_fils       INTEGER NOT NULL CHECK (typeof(reward_fils) = 'integer' AND reward_fils >= 0),
  status            TEXT NOT NULL CHECK (status IN ('upcoming','completed','postponed','cancelled')),
  cancelled_payable INTEGER NOT NULL DEFAULT 0 CHECK (cancelled_payable IN (0,1)),
  notes             TEXT NOT NULL DEFAULT '',
  archived          INTEGER NOT NULL DEFAULT 0 CHECK (archived IN (0,1)),
  created_at        TEXT NOT NULL,
  updated_at        TEXT NOT NULL,
  CHECK (home_club_id <> away_club_id),
  CHECK (cancelled_payable = 0 OR status = 'cancelled')
);
--;;
CREATE INDEX idx_matches_date ON matches(match_date);
--;;
CREATE INDEX idx_matches_competition ON matches(competition_id);
--;;
CREATE INDEX idx_matches_home ON matches(home_club_id);
--;;
CREATE INDEX idx_matches_away ON matches(away_club_id);
--;;
-- الدفعات لا تُحذف ولا تُعدّل: التصحيح يتم بالإلغاء ثم دفعة بديلة مرتبطة بها
CREATE TABLE payments (
  id                  TEXT PRIMARY KEY NOT NULL,
  idempotency_key     TEXT NOT NULL UNIQUE,
  kind                TEXT NOT NULL CHECK (kind IN ('single','bulk')),
  amount_fils         INTEGER NOT NULL CHECK (typeof(amount_fils) = 'integer' AND amount_fils > 0),
  received_on         TEXT NOT NULL CHECK (received_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
  notes               TEXT NOT NULL DEFAULT '',
  sealed              INTEGER NOT NULL DEFAULT 0 CHECK (sealed IN (0,1)),
  voided              INTEGER NOT NULL DEFAULT 0 CHECK (voided IN (0,1)),
  void_reason         TEXT NOT NULL DEFAULT '',
  voided_at           TEXT,
  replaces_payment_id TEXT REFERENCES payments(id),
  created_at          TEXT NOT NULL
);
--;;
CREATE INDEX idx_payments_date ON payments(received_on);
--;;
CREATE TABLE payment_allocations (
  id          TEXT PRIMARY KEY NOT NULL,
  payment_id  TEXT NOT NULL REFERENCES payments(id) ON DELETE RESTRICT,
  match_id    TEXT NOT NULL REFERENCES matches(id) ON DELETE RESTRICT,
  amount_fils INTEGER NOT NULL CHECK (typeof(amount_fils) = 'integer' AND amount_fils > 0),
  UNIQUE (payment_id, match_id)
);
--;;
CREATE INDEX idx_alloc_match ON payment_allocations(match_id);
--;;
CREATE TABLE financial_ledger (
  seq         INTEGER PRIMARY KEY AUTOINCREMENT,
  event       TEXT NOT NULL CHECK (event IN ('payment_recorded','payment_replacement','payment_voided','reward_changed','status_changed')),
  payment_id  TEXT,
  match_id    TEXT,
  amount_fils INTEGER NOT NULL DEFAULT 0,
  old_value   TEXT NOT NULL DEFAULT '',
  new_value   TEXT NOT NULL DEFAULT '',
  reason      TEXT NOT NULL DEFAULT '',
  created_at  TEXT NOT NULL
);
--;;
CREATE INDEX idx_ledger_payment ON financial_ledger(payment_id);
--;;
CREATE TABLE change_log (
  seq        INTEGER PRIMARY KEY AUTOINCREMENT,
  entity     TEXT NOT NULL,
  entity_id  TEXT NOT NULL,
  action     TEXT NOT NULL,
  old_value  TEXT NOT NULL DEFAULT '',
  new_value  TEXT NOT NULL DEFAULT '',
  created_at TEXT NOT NULL
);
--;;
CREATE VIEW v_active_allocations AS
SELECT a.id, a.payment_id, a.match_id, a.amount_fils, p.received_on
FROM payment_allocations a
JOIN payments p ON p.id = a.payment_id
WHERE p.sealed = 1 AND p.voided = 0;
--;;
CREATE VIEW v_matches AS
SELECT x.*,
  CASE WHEN x.is_due = 1 THEN x.reward_fils ELSE 0 END AS due_fils,
  CASE WHEN x.is_due = 1 THEN x.reward_fils - x.paid_fils ELSE 0 END AS remaining_fils,
  CASE
    WHEN x.is_due = 0 OR x.reward_fils = 0 THEN 'none'
    WHEN x.paid_fils = 0 THEN 'unpaid'
    WHEN x.paid_fils < x.reward_fils THEN 'partial'
    ELSE 'full'
  END AS pay_state
FROM (
  SELECT m.*,
    CASE WHEN m.status = 'completed' OR (m.status = 'cancelled' AND m.cancelled_payable = 1) THEN 1 ELSE 0 END AS is_due,
    (SELECT ifnull(SUM(a.amount_fils), 0) FROM v_active_allocations a WHERE a.match_id = m.id) AS paid_fils,
    c.name    AS competition_name,
    h.name_ar AS home_name, h.name_en AS home_name_en, h.country AS home_country,
    w.name_ar AS away_name, w.name_en AS away_name_en, w.country AS away_country
  FROM matches m
  JOIN competitions c ON c.id = m.competition_id
  JOIN clubs h ON h.id = m.home_club_id
  JOIN clubs w ON w.id = m.away_club_id
) x;
--;;
-- ===== قيود النظام المالي =====
CREATE TRIGGER trg_alloc_insert BEFORE INSERT ON payment_allocations
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN
  SELECT RAISE(ABORT, 'ERR_PAYMENT_CLOSED')
    WHERE EXISTS (SELECT 1 FROM payments WHERE id = NEW.payment_id AND (sealed = 1 OR voided = 1));
  SELECT RAISE(ABORT, 'ERR_MATCH_NOT_DUE')
    WHERE EXISTS (SELECT 1 FROM v_matches WHERE id = NEW.match_id AND is_due = 0);
  SELECT RAISE(ABORT, 'ERR_OVERPAID')
    WHERE EXISTS (SELECT 1 FROM v_matches WHERE id = NEW.match_id AND paid_fils + NEW.amount_fils > reward_fils);
END;
--;;
CREATE TRIGGER trg_alloc_update BEFORE UPDATE ON payment_allocations
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN SELECT RAISE(ABORT, 'ERR_IMMUTABLE'); END;
--;;
CREATE TRIGGER trg_alloc_delete BEFORE DELETE ON payment_allocations
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN SELECT RAISE(ABORT, 'ERR_IMMUTABLE'); END;
--;;
CREATE TRIGGER trg_payment_insert BEFORE INSERT ON payments
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring') AND (NEW.sealed <> 0 OR NEW.voided <> 0)
BEGIN SELECT RAISE(ABORT, 'ERR_IMMUTABLE'); END;
--;;
CREATE TRIGGER trg_payment_update BEFORE UPDATE ON payments
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN
  SELECT RAISE(ABORT, 'ERR_IMMUTABLE')
    WHERE NEW.id <> OLD.id OR NEW.idempotency_key <> OLD.idempotency_key OR NEW.kind <> OLD.kind
       OR NEW.amount_fils <> OLD.amount_fils OR NEW.received_on <> OLD.received_on OR NEW.notes <> OLD.notes
       OR NEW.created_at <> OLD.created_at OR NEW.replaces_payment_id IS NOT OLD.replaces_payment_id
       OR OLD.voided = 1 OR NEW.sealed < OLD.sealed OR (NEW.voided = 1 AND NEW.sealed = 0);
  SELECT RAISE(ABORT, 'ERR_SUM_MISMATCH')
    WHERE OLD.sealed = 0 AND NEW.sealed = 1
      AND NEW.amount_fils <> (SELECT ifnull(SUM(amount_fils), 0) FROM payment_allocations WHERE payment_id = NEW.id);
END;
--;;
CREATE TRIGGER trg_payment_delete BEFORE DELETE ON payments
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN SELECT RAISE(ABORT, 'ERR_IMMUTABLE'); END;
--;;
CREATE TRIGGER trg_match_update BEFORE UPDATE ON matches
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN
  SELECT RAISE(ABORT, 'ERR_REWARD_BELOW_PAID')
    WHERE NEW.reward_fils < (SELECT ifnull(SUM(amount_fils), 0) FROM v_active_allocations WHERE match_id = OLD.id);
  SELECT RAISE(ABORT, 'ERR_HAS_PAYMENTS')
    WHERE NOT (NEW.status = 'completed' OR (NEW.status = 'cancelled' AND NEW.cancelled_payable = 1))
      AND EXISTS (SELECT 1 FROM v_active_allocations WHERE match_id = OLD.id);
END;
--;;
CREATE TRIGGER trg_match_delete BEFORE DELETE ON matches
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN
  SELECT RAISE(ABORT, 'ERR_HAS_HISTORY')
    WHERE EXISTS (SELECT 1 FROM payment_allocations WHERE match_id = OLD.id);
END;
--;;
CREATE TRIGGER trg_ledger_update BEFORE UPDATE ON financial_ledger
BEGIN SELECT RAISE(ABORT, 'ERR_IMMUTABLE'); END;
--;;
CREATE TRIGGER trg_ledger_delete BEFORE DELETE ON financial_ledger
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN SELECT RAISE(ABORT, 'ERR_IMMUTABLE'); END;
--;;
-- ===== التوثيق التلقائي في السجل المالي =====
CREATE TRIGGER trg_log_payment_sealed AFTER UPDATE OF sealed ON payments
WHEN OLD.sealed = 0 AND NEW.sealed = 1 AND NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN
  INSERT INTO financial_ledger(event, payment_id, amount_fils, old_value, reason, created_at)
  VALUES (CASE WHEN NEW.replaces_payment_id IS NULL THEN 'payment_recorded' ELSE 'payment_replacement' END,
          NEW.id, NEW.amount_fils, ifnull(NEW.replaces_payment_id, ''), NEW.notes,
          strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'));
END;
--;;
CREATE TRIGGER trg_log_payment_voided AFTER UPDATE OF voided ON payments
WHEN OLD.voided = 0 AND NEW.voided = 1 AND NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN
  INSERT INTO financial_ledger(event, payment_id, amount_fils, reason, created_at)
  VALUES ('payment_voided', NEW.id, NEW.amount_fils, NEW.void_reason,
          strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'));
END;
--;;
CREATE TRIGGER trg_log_reward AFTER UPDATE OF reward_fils ON matches
WHEN OLD.reward_fils <> NEW.reward_fils AND NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN
  INSERT INTO financial_ledger(event, match_id, amount_fils, old_value, new_value, created_at)
  VALUES ('reward_changed', NEW.id, NEW.reward_fils - OLD.reward_fils, OLD.reward_fils, NEW.reward_fils,
          strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'));
END;
--;;
CREATE TRIGGER trg_log_status AFTER UPDATE OF status, cancelled_payable ON matches
WHEN (OLD.status <> NEW.status OR OLD.cancelled_payable <> NEW.cancelled_payable)
 AND NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN
  INSERT INTO financial_ledger(event, match_id, amount_fils, old_value, new_value, created_at)
  VALUES ('status_changed', NEW.id, NEW.reward_fils,
          CASE WHEN OLD.cancelled_payable = 1 THEN 'cancelled_payable' ELSE OLD.status END,
          CASE WHEN NEW.cancelled_payable = 1 THEN 'cancelled_payable' ELSE NEW.status END,
          strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'));
END;
