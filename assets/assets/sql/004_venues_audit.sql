-- الملاعب، والمستخدمون المحليون، وسجل تدقيق يكتبه محرك قاعدة البيانات نفسه فلا تفلت منه أي شاشة.
CREATE TABLE venues (
  id         TEXT PRIMARY KEY NOT NULL,
  name       TEXT NOT NULL CHECK (length(trim(name)) > 0),
  name_key   TEXT NOT NULL UNIQUE,
  city       TEXT NOT NULL DEFAULT '',
  notes      TEXT NOT NULL DEFAULT '',
  archived   INTEGER NOT NULL DEFAULT 0 CHECK (archived IN (0,1)),
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);
--;;
-- لا تدخل في النسخ الاحتياطية
CREATE TABLE app_users (
  id          TEXT PRIMARY KEY NOT NULL,
  name        TEXT NOT NULL UNIQUE CHECK (length(trim(name)) > 0),
  permissions TEXT NOT NULL DEFAULT '',
  salt        TEXT NOT NULL,
  pin_hash    TEXT NOT NULL,
  created_at  TEXT NOT NULL,
  updated_at  TEXT NOT NULL
);
--;;
CREATE TABLE audit_log (
  seq       INTEGER PRIMARY KEY AUTOINCREMENT,
  at        TEXT NOT NULL,
  actor     TEXT NOT NULL,
  entity    TEXT NOT NULL,
  entity_id TEXT NOT NULL,
  action    TEXT NOT NULL CHECK (action IN ('add','edit','delete')),
  title     TEXT NOT NULL DEFAULT '',
  changes   TEXT NOT NULL DEFAULT ''
);
--;;
CREATE INDEX idx_audit_entity ON audit_log(entity, entity_id);
--;;
CREATE TRIGGER trg_audit_update BEFORE UPDATE ON audit_log
BEGIN SELECT RAISE(ABORT, 'ERR_IMMUTABLE'); END;
--;;
CREATE TRIGGER trg_audit_delete BEFORE DELETE ON audit_log
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN SELECT RAISE(ABORT, 'ERR_IMMUTABLE'); END;
--;;
CREATE TRIGGER trg_audit_matches_add AFTER INSERT ON matches
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key IN ('restoring', 'seeding'))
BEGIN
  INSERT INTO audit_log(at, actor, entity, entity_id, action, title, changes)
  VALUES (strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'),
          ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم'), 'match', NEW.id, 'add',
          ifnull((SELECT name_ar FROM clubs WHERE id = NEW.home_club_id), '؟') || ' × ' || ifnull((SELECT name_ar FROM clubs WHERE id = NEW.away_club_id), '؟') || ' · ' || NEW.match_date,
          '');
END;
--;;
CREATE TRIGGER trg_audit_matches_edit AFTER UPDATE ON matches
WHEN (OLD.competition_id IS NOT NEW.competition_id OR OLD.home_club_id IS NOT NEW.home_club_id OR OLD.away_club_id IS NOT NEW.away_club_id OR OLD.match_date IS NOT NEW.match_date OR OLD.match_time IS NOT NEW.match_time OR OLD.venue IS NOT NEW.venue OR OLD.reward_fils IS NOT NEW.reward_fils OR OLD.status IS NOT NEW.status OR OLD.home_score IS NOT NEW.home_score OR OLD.away_score IS NOT NEW.away_score OR OLD.notes IS NOT NEW.notes OR OLD.archived IS NOT NEW.archived)
 AND NOT EXISTS (SELECT 1 FROM app_meta WHERE key IN ('restoring', 'seeding'))
BEGIN
  INSERT INTO audit_log(at, actor, entity, entity_id, action, title, changes)
  VALUES (strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'),
          ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم'), 'match', NEW.id, 'edit',
          ifnull((SELECT name_ar FROM clubs WHERE id = NEW.home_club_id), '؟') || ' × ' || ifnull((SELECT name_ar FROM clubs WHERE id = NEW.away_club_id), '؟') || ' · ' || NEW.match_date,
          CASE WHEN OLD.competition_id IS NOT NEW.competition_id THEN 'البطولة: ' || ifnull(ifnull((SELECT name FROM competitions WHERE id = OLD.competition_id), '؟'), 'فارغ') || ' ← ' || ifnull(ifnull((SELECT name FROM competitions WHERE id = NEW.competition_id), '؟'), 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.home_club_id IS NOT NEW.home_club_id THEN 'المضيف: ' || ifnull(ifnull((SELECT name_ar FROM clubs WHERE id = OLD.home_club_id), '؟'), 'فارغ') || ' ← ' || ifnull(ifnull((SELECT name_ar FROM clubs WHERE id = NEW.home_club_id), '؟'), 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.away_club_id IS NOT NEW.away_club_id THEN 'الضيف: ' || ifnull(ifnull((SELECT name_ar FROM clubs WHERE id = OLD.away_club_id), '؟'), 'فارغ') || ' ← ' || ifnull(ifnull((SELECT name_ar FROM clubs WHERE id = NEW.away_club_id), '؟'), 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.match_date IS NOT NEW.match_date THEN 'التاريخ: ' || ifnull(OLD.match_date, 'فارغ') || ' ← ' || ifnull(NEW.match_date, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.match_time IS NOT NEW.match_time THEN 'الوقت: ' || ifnull(OLD.match_time, 'فارغ') || ' ← ' || ifnull(NEW.match_time, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.venue IS NOT NEW.venue THEN 'الملعب: ' || ifnull(OLD.venue, 'فارغ') || ' ← ' || ifnull(NEW.venue, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.reward_fils IS NOT NEW.reward_fils THEN 'المكافأة: ' || ifnull(printf('%.3f د.ب', OLD.reward_fils / 1000.0), 'فارغ') || ' ← ' || ifnull(printf('%.3f د.ب', NEW.reward_fils / 1000.0), 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.status IS NOT NEW.status THEN 'الحالة: ' || ifnull(CASE OLD.status WHEN 'upcoming' THEN 'قادمة' WHEN 'completed' THEN 'مكتملة' WHEN 'postponed' THEN 'مؤجلة' ELSE 'ملغاة' END, 'فارغ') || ' ← ' || ifnull(CASE NEW.status WHEN 'upcoming' THEN 'قادمة' WHEN 'completed' THEN 'مكتملة' WHEN 'postponed' THEN 'مؤجلة' ELSE 'ملغاة' END, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.home_score IS NOT NEW.home_score THEN 'أهداف المضيف: ' || ifnull(OLD.home_score, 'فارغ') || ' ← ' || ifnull(NEW.home_score, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.away_score IS NOT NEW.away_score THEN 'أهداف الضيف: ' || ifnull(OLD.away_score, 'فارغ') || ' ← ' || ifnull(NEW.away_score, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.notes IS NOT NEW.notes THEN 'ملاحظات: ' || ifnull(OLD.notes, 'فارغ') || ' ← ' || ifnull(NEW.notes, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.archived IS NOT NEW.archived THEN 'مؤرشفة: ' || ifnull(CASE OLD.archived WHEN 1 THEN 'نعم' ELSE 'لا' END, 'فارغ') || ' ← ' || ifnull(CASE NEW.archived WHEN 1 THEN 'نعم' ELSE 'لا' END, 'فارغ') || char(10) ELSE '' END);
END;
--;;
CREATE TRIGGER trg_audit_matches_delete AFTER DELETE ON matches
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key IN ('restoring', 'seeding'))
BEGIN
  INSERT INTO audit_log(at, actor, entity, entity_id, action, title, changes)
  VALUES (strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'),
          ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم'), 'match', OLD.id, 'delete',
          ifnull((SELECT name_ar FROM clubs WHERE id = OLD.home_club_id), '؟') || ' × ' || ifnull((SELECT name_ar FROM clubs WHERE id = OLD.away_club_id), '؟') || ' · ' || OLD.match_date,
          '');
END;
--;;
CREATE TRIGGER trg_audit_league_results_add AFTER INSERT ON league_results
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key IN ('restoring', 'seeding'))
BEGIN
  INSERT INTO audit_log(at, actor, entity, entity_id, action, title, changes)
  VALUES (strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'),
          ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم'), 'result', NEW.id, 'add',
          ifnull((SELECT name_ar FROM clubs WHERE id = NEW.home_club_id), '؟') || ' ' || NEW.home_score || ' : ' || NEW.away_score || ' ' || ifnull((SELECT name_ar FROM clubs WHERE id = NEW.away_club_id), '؟') || ' · ' || NEW.match_date,
          '');
END;
--;;
CREATE TRIGGER trg_audit_league_results_edit AFTER UPDATE ON league_results
WHEN (OLD.home_club_id IS NOT NEW.home_club_id OR OLD.away_club_id IS NOT NEW.away_club_id OR OLD.match_date IS NOT NEW.match_date OR OLD.home_score IS NOT NEW.home_score OR OLD.away_score IS NOT NEW.away_score)
 AND NOT EXISTS (SELECT 1 FROM app_meta WHERE key IN ('restoring', 'seeding'))
BEGIN
  INSERT INTO audit_log(at, actor, entity, entity_id, action, title, changes)
  VALUES (strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'),
          ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم'), 'result', NEW.id, 'edit',
          ifnull((SELECT name_ar FROM clubs WHERE id = NEW.home_club_id), '؟') || ' ' || NEW.home_score || ' : ' || NEW.away_score || ' ' || ifnull((SELECT name_ar FROM clubs WHERE id = NEW.away_club_id), '؟') || ' · ' || NEW.match_date,
          CASE WHEN OLD.home_club_id IS NOT NEW.home_club_id THEN 'المضيف: ' || ifnull(ifnull((SELECT name_ar FROM clubs WHERE id = OLD.home_club_id), '؟'), 'فارغ') || ' ← ' || ifnull(ifnull((SELECT name_ar FROM clubs WHERE id = NEW.home_club_id), '؟'), 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.away_club_id IS NOT NEW.away_club_id THEN 'الضيف: ' || ifnull(ifnull((SELECT name_ar FROM clubs WHERE id = OLD.away_club_id), '؟'), 'فارغ') || ' ← ' || ifnull(ifnull((SELECT name_ar FROM clubs WHERE id = NEW.away_club_id), '؟'), 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.match_date IS NOT NEW.match_date THEN 'التاريخ: ' || ifnull(OLD.match_date, 'فارغ') || ' ← ' || ifnull(NEW.match_date, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.home_score IS NOT NEW.home_score THEN 'أهداف المضيف: ' || ifnull(OLD.home_score, 'فارغ') || ' ← ' || ifnull(NEW.home_score, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.away_score IS NOT NEW.away_score THEN 'أهداف الضيف: ' || ifnull(OLD.away_score, 'فارغ') || ' ← ' || ifnull(NEW.away_score, 'فارغ') || char(10) ELSE '' END);
END;
--;;
CREATE TRIGGER trg_audit_league_results_delete AFTER DELETE ON league_results
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key IN ('restoring', 'seeding'))
BEGIN
  INSERT INTO audit_log(at, actor, entity, entity_id, action, title, changes)
  VALUES (strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'),
          ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم'), 'result', OLD.id, 'delete',
          ifnull((SELECT name_ar FROM clubs WHERE id = OLD.home_club_id), '؟') || ' ' || OLD.home_score || ' : ' || OLD.away_score || ' ' || ifnull((SELECT name_ar FROM clubs WHERE id = OLD.away_club_id), '؟') || ' · ' || OLD.match_date,
          '');
END;
--;;
CREATE TRIGGER trg_audit_clubs_add AFTER INSERT ON clubs
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key IN ('restoring', 'seeding'))
BEGIN
  INSERT INTO audit_log(at, actor, entity, entity_id, action, title, changes)
  VALUES (strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'),
          ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم'), 'club', NEW.id, 'add',
          NEW.name_ar,
          '');
END;
--;;
CREATE TRIGGER trg_audit_clubs_edit AFTER UPDATE ON clubs
WHEN (OLD.name_ar IS NOT NEW.name_ar OR OLD.name_en IS NOT NEW.name_en OR OLD.country IS NOT NEW.country OR OLD.logo IS NOT NEW.logo OR OLD.archived IS NOT NEW.archived OR OLD.merged_into IS NOT NEW.merged_into)
 AND NOT EXISTS (SELECT 1 FROM app_meta WHERE key IN ('restoring', 'seeding'))
BEGIN
  INSERT INTO audit_log(at, actor, entity, entity_id, action, title, changes)
  VALUES (strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'),
          ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم'), 'club', NEW.id, 'edit',
          NEW.name_ar,
          CASE WHEN OLD.name_ar IS NOT NEW.name_ar THEN 'الاسم: ' || ifnull(OLD.name_ar, 'فارغ') || ' ← ' || ifnull(NEW.name_ar, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.name_en IS NOT NEW.name_en THEN 'الاسم الإنجليزي: ' || ifnull(OLD.name_en, 'فارغ') || ' ← ' || ifnull(NEW.name_en, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.country IS NOT NEW.country THEN 'الدولة: ' || ifnull(OLD.country, 'فارغ') || ' ← ' || ifnull(NEW.country, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.logo IS NOT NEW.logo THEN 'الشعار: ' || ifnull(CASE WHEN OLD.logo IS NULL THEN 'بلا شعار' ELSE 'شعار (' || length(OLD.logo) || ' بايت)' END, 'فارغ') || ' ← ' || ifnull(CASE WHEN NEW.logo IS NULL THEN 'بلا شعار' ELSE 'شعار (' || length(NEW.logo) || ' بايت)' END, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.archived IS NOT NEW.archived THEN 'مؤرشف: ' || ifnull(CASE OLD.archived WHEN 1 THEN 'نعم' ELSE 'لا' END, 'فارغ') || ' ← ' || ifnull(CASE NEW.archived WHEN 1 THEN 'نعم' ELSE 'لا' END, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.merged_into IS NOT NEW.merged_into THEN 'مدموج في: ' || ifnull(CASE WHEN OLD.merged_into IS NULL THEN '' ELSE ifnull((SELECT name_ar FROM clubs WHERE id = OLD.merged_into), '؟') END, 'فارغ') || ' ← ' || ifnull(CASE WHEN NEW.merged_into IS NULL THEN '' ELSE ifnull((SELECT name_ar FROM clubs WHERE id = NEW.merged_into), '؟') END, 'فارغ') || char(10) ELSE '' END);
END;
--;;
CREATE TRIGGER trg_audit_competitions_add AFTER INSERT ON competitions
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key IN ('restoring', 'seeding'))
BEGIN
  INSERT INTO audit_log(at, actor, entity, entity_id, action, title, changes)
  VALUES (strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'),
          ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم'), 'competition', NEW.id, 'add',
          NEW.name,
          '');
END;
--;;
CREATE TRIGGER trg_audit_competitions_edit AFTER UPDATE ON competitions
WHEN (OLD.name IS NOT NEW.name OR OLD.season IS NOT NEW.season OR OLD.default_reward_fils IS NOT NEW.default_reward_fils OR OLD.archived IS NOT NEW.archived)
 AND NOT EXISTS (SELECT 1 FROM app_meta WHERE key IN ('restoring', 'seeding'))
BEGIN
  INSERT INTO audit_log(at, actor, entity, entity_id, action, title, changes)
  VALUES (strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'),
          ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم'), 'competition', NEW.id, 'edit',
          NEW.name,
          CASE WHEN OLD.name IS NOT NEW.name THEN 'الاسم: ' || ifnull(OLD.name, 'فارغ') || ' ← ' || ifnull(NEW.name, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.season IS NOT NEW.season THEN 'الموسم: ' || ifnull(OLD.season, 'فارغ') || ' ← ' || ifnull(NEW.season, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.default_reward_fils IS NOT NEW.default_reward_fils THEN 'المكافأة الافتراضية: ' || ifnull(printf('%.3f د.ب', OLD.default_reward_fils / 1000.0), 'فارغ') || ' ← ' || ifnull(printf('%.3f د.ب', NEW.default_reward_fils / 1000.0), 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.archived IS NOT NEW.archived THEN 'مؤرشفة: ' || ifnull(CASE OLD.archived WHEN 1 THEN 'نعم' ELSE 'لا' END, 'فارغ') || ' ← ' || ifnull(CASE NEW.archived WHEN 1 THEN 'نعم' ELSE 'لا' END, 'فارغ') || char(10) ELSE '' END);
END;
--;;
CREATE TRIGGER trg_audit_venues_add AFTER INSERT ON venues
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key IN ('restoring', 'seeding'))
BEGIN
  INSERT INTO audit_log(at, actor, entity, entity_id, action, title, changes)
  VALUES (strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'),
          ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم'), 'venue', NEW.id, 'add',
          NEW.name,
          '');
END;
--;;
CREATE TRIGGER trg_audit_venues_edit AFTER UPDATE ON venues
WHEN (OLD.name IS NOT NEW.name OR OLD.city IS NOT NEW.city OR OLD.notes IS NOT NEW.notes OR OLD.archived IS NOT NEW.archived)
 AND NOT EXISTS (SELECT 1 FROM app_meta WHERE key IN ('restoring', 'seeding'))
BEGIN
  INSERT INTO audit_log(at, actor, entity, entity_id, action, title, changes)
  VALUES (strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'),
          ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم'), 'venue', NEW.id, 'edit',
          NEW.name,
          CASE WHEN OLD.name IS NOT NEW.name THEN 'الاسم: ' || ifnull(OLD.name, 'فارغ') || ' ← ' || ifnull(NEW.name, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.city IS NOT NEW.city THEN 'المدينة: ' || ifnull(OLD.city, 'فارغ') || ' ← ' || ifnull(NEW.city, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.notes IS NOT NEW.notes THEN 'ملاحظات: ' || ifnull(OLD.notes, 'فارغ') || ' ← ' || ifnull(NEW.notes, 'فارغ') || char(10) ELSE '' END ||
          CASE WHEN OLD.archived IS NOT NEW.archived THEN 'مؤرشف: ' || ifnull(CASE OLD.archived WHEN 1 THEN 'نعم' ELSE 'لا' END, 'فارغ') || ' ← ' || ifnull(CASE NEW.archived WHEN 1 THEN 'نعم' ELSE 'لا' END, 'فارغ') || char(10) ELSE '' END);
END;
--;;
CREATE TRIGGER trg_audit_venues_delete AFTER DELETE ON venues
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key IN ('restoring', 'seeding'))
BEGIN
  INSERT INTO audit_log(at, actor, entity, entity_id, action, title, changes)
  VALUES (strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'),
          ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم'), 'venue', OLD.id, 'delete',
          OLD.name,
          '');
END;
--;;
CREATE TRIGGER trg_audit_payment_add AFTER UPDATE OF sealed ON payments
WHEN OLD.sealed = 0 AND NEW.sealed = 1 AND NOT EXISTS (SELECT 1 FROM app_meta WHERE key IN ('restoring', 'seeding'))
BEGIN
  INSERT INTO audit_log(at, actor, entity, entity_id, action, title, changes)
  VALUES (strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'),
          ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم'), 'payment', NEW.id, 'add',
          'استلام ' || printf('%.3f د.ب', NEW.amount_fils / 1000.0) || ' بتاريخ ' || NEW.received_on,
          NEW.notes);
END;
--;;
CREATE TRIGGER trg_audit_payment_void AFTER UPDATE OF voided ON payments
WHEN OLD.voided = 0 AND NEW.voided = 1 AND NOT EXISTS (SELECT 1 FROM app_meta WHERE key IN ('restoring', 'seeding'))
BEGIN
  INSERT INTO audit_log(at, actor, entity, entity_id, action, title, changes)
  VALUES (strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'),
          ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم'), 'payment', NEW.id, 'delete',
          'إلغاء دفعة ' || printf('%.3f د.ب', NEW.amount_fils / 1000.0),
          NEW.void_reason);
END;
