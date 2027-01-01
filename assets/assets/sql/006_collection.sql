-- منظومة التحصيل: سند مرقّم لكل عملية، ورصيد دائن مستقل، ورقم قصير لكل مباراة.
-- لا يُعدَّل أي سجل مالي سابق؛ الدفعات القديمة تُمنح سنداتها بترتيب تسجيلها (Sql.backfillReceipts).
ALTER TABLE matches ADD COLUMN number INTEGER;
--;;
UPDATE matches SET number = (
  SELECT COUNT(*) FROM matches q
  WHERE q.created_at < matches.created_at OR (q.created_at = matches.created_at AND q.rowid <= matches.rowid));
--;;
CREATE UNIQUE INDEX idx_matches_number ON matches(number) WHERE number IS NOT NULL;
--;;
CREATE TRIGGER trg_match_number AFTER INSERT ON matches
WHEN NEW.number IS NULL
BEGIN
  UPDATE matches SET number = (SELECT ifnull(MAX(number), 0) + 1 FROM matches) WHERE id = NEW.id;
END;
--;;
-- المتبقي من المباراة بعد السداد كما كان لحظة السند. فارغ في الدفعات التي سبقت هذه الميزة.
ALTER TABLE payment_allocations ADD COLUMN remaining_after_fils INTEGER;
--;;
-- المعادلة الثابتة لكل سند: المقبوض = الموزّع على المباريات + ما أضيف إلى الرصيد الدائن (سالب عند الصرف منه).
CREATE TABLE receipts (
  id                   TEXT PRIMARY KEY NOT NULL,
  serial               INTEGER NOT NULL UNIQUE CHECK (typeof(serial) = 'integer' AND serial > 0),
  operation_key        TEXT NOT NULL UNIQUE,
  payment_id           TEXT UNIQUE REFERENCES payments(id),
  competition_id       TEXT REFERENCES competitions(id) ON DELETE RESTRICT,
  method               TEXT NOT NULL CHECK (method IN ('single','league','mixed','settle','refund')),
  cash_fils            INTEGER NOT NULL CHECK (typeof(cash_fils) = 'integer'),
  allocated_fils       INTEGER NOT NULL CHECK (typeof(allocated_fils) = 'integer' AND allocated_fils >= 0),
  credit_fils          INTEGER NOT NULL DEFAULT 0 CHECK (typeof(credit_fils) = 'integer'),
  remaining_after_fils INTEGER,
  received_on          TEXT NOT NULL CHECK (received_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
  channel              TEXT NOT NULL DEFAULT '' CHECK (channel IN ('','cash','transfer','benefit','cheque','other')),
  reference            TEXT NOT NULL DEFAULT '',
  payer                TEXT NOT NULL DEFAULT '',
  notes                TEXT NOT NULL DEFAULT '',
  actor                TEXT NOT NULL DEFAULT '',
  voided               INTEGER NOT NULL DEFAULT 0 CHECK (voided IN (0,1)),
  void_reason          TEXT NOT NULL DEFAULT '',
  voided_at            TEXT,
  voided_by            TEXT NOT NULL DEFAULT '',
  replaces_receipt_id  TEXT REFERENCES receipts(id),
  created_at           TEXT NOT NULL,
  CHECK (cash_fils = allocated_fils + credit_fils),
  CHECK ((method = 'refund' AND cash_fils < 0 AND payment_id IS NULL) OR (method <> 'refund' AND cash_fils >= 0)),
  CHECK ((payment_id IS NULL) = (allocated_fils = 0)),
  CHECK (credit_fils = 0 OR competition_id IS NOT NULL)
);
--;;
CREATE INDEX idx_receipts_date ON receipts(received_on);
--;;
CREATE INDEX idx_receipts_competition ON receipts(competition_id);
--;;
-- التحويل أو الشيك الواحد لا يُسجَّل مرتين. إلغاء السند يحرر مرجعه ليُعاد تسجيله صحيحاً.
CREATE UNIQUE INDEX idx_receipts_reference ON receipts(reference) WHERE reference <> '' AND voided = 0;
--;;
-- حركة الرصيد الدائن لكل دوري: إضافة فقط، والرصيد هو مجموعها.
CREATE TABLE credit_entries (
  seq            INTEGER PRIMARY KEY AUTOINCREMENT,
  competition_id TEXT NOT NULL REFERENCES competitions(id) ON DELETE RESTRICT,
  receipt_id     TEXT NOT NULL REFERENCES receipts(id),
  event          TEXT NOT NULL CHECK (event IN ('credit_added','credit_used','credit_refunded','credit_reversed')),
  amount_fils    INTEGER NOT NULL CHECK (typeof(amount_fils) = 'integer' AND amount_fils <> 0),
  reason         TEXT NOT NULL DEFAULT '',
  created_at     TEXT NOT NULL
);
--;;
CREATE INDEX idx_credit_competition ON credit_entries(competition_id);
--;;
CREATE INDEX idx_credit_receipt ON credit_entries(receipt_id);
--;;
CREATE TRIGGER trg_credit_insert BEFORE INSERT ON credit_entries
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN
  SELECT RAISE(ABORT, 'ERR_CREDIT_REVERSED')
    WHERE NEW.event = 'credit_reversed' AND NEW.amount_fils < 0
      AND (SELECT ifnull(SUM(amount_fils), 0) FROM credit_entries WHERE competition_id = NEW.competition_id) + NEW.amount_fils < 0;
  SELECT RAISE(ABORT, 'ERR_CREDIT_BALANCE')
    WHERE (SELECT ifnull(SUM(amount_fils), 0) FROM credit_entries WHERE competition_id = NEW.competition_id) + NEW.amount_fils < 0;
END;
--;;
CREATE TRIGGER trg_credit_update BEFORE UPDATE ON credit_entries
BEGIN SELECT RAISE(ABORT, 'ERR_IMMUTABLE'); END;
--;;
CREATE TRIGGER trg_credit_delete BEFORE DELETE ON credit_entries
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN SELECT RAISE(ABORT, 'ERR_IMMUTABLE'); END;
--;;
CREATE TRIGGER trg_receipt_insert BEFORE INSERT ON receipts
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN
  SELECT RAISE(ABORT, 'ERR_SUM_MISMATCH')
    WHERE NEW.payment_id IS NOT NULL
      AND NEW.allocated_fils <> (SELECT amount_fils FROM payments WHERE id = NEW.payment_id);
END;
--;;
-- أعلى رقم صدر يبقى محفوظاً خارج النسخ الاحتياطية، فاستعادة نسخة قديمة لا تعيد إصدار رقم سُلِّم لأحد.
CREATE TRIGGER trg_receipt_serial AFTER INSERT ON receipts
WHEN NEW.serial > ifnull((SELECT CAST(value AS INTEGER) FROM app_meta WHERE key = 'receipt_serial'), 0)
BEGIN
  INSERT OR REPLACE INTO app_meta(key, value) VALUES ('receipt_serial', CAST(NEW.serial AS TEXT));
END;
--;;
CREATE TRIGGER trg_receipt_credit AFTER INSERT ON receipts
WHEN NEW.credit_fils <> 0 AND NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN
  INSERT INTO credit_entries(competition_id, receipt_id, event, amount_fils, reason, created_at)
  VALUES (NEW.competition_id, NEW.id,
          CASE WHEN NEW.method = 'refund' THEN 'credit_refunded' WHEN NEW.credit_fils > 0 THEN 'credit_added' ELSE 'credit_used' END,
          NEW.credit_fils, NEW.notes, NEW.created_at);
END;
--;;
CREATE TRIGGER trg_receipt_update BEFORE UPDATE ON receipts
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN
  SELECT RAISE(ABORT, 'ERR_IMMUTABLE')
    WHERE OLD.voided = 1 OR NEW.voided <> 1
       OR NEW.id <> OLD.id OR NEW.serial <> OLD.serial OR NEW.operation_key <> OLD.operation_key
       OR NEW.payment_id IS NOT OLD.payment_id OR NEW.competition_id IS NOT OLD.competition_id OR NEW.method <> OLD.method
       OR NEW.cash_fils <> OLD.cash_fils OR NEW.allocated_fils <> OLD.allocated_fils OR NEW.credit_fils <> OLD.credit_fils
       OR NEW.remaining_after_fils IS NOT OLD.remaining_after_fils OR NEW.received_on <> OLD.received_on
       OR NEW.channel <> OLD.channel OR NEW.reference <> OLD.reference OR NEW.payer <> OLD.payer OR NEW.notes <> OLD.notes
       OR NEW.actor <> OLD.actor OR NEW.replaces_receipt_id IS NOT OLD.replaces_receipt_id OR NEW.created_at <> OLD.created_at
       OR EXISTS (SELECT 1 FROM payments WHERE id = NEW.payment_id AND voided = 0);
END;
--;;
CREATE TRIGGER trg_receipt_delete BEFORE DELETE ON receipts
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN SELECT RAISE(ABORT, 'ERR_IMMUTABLE'); END;
--;;
-- لا تُعتمد دفعة بلا سند
CREATE TRIGGER trg_payment_receipt BEFORE UPDATE OF sealed ON payments
WHEN OLD.sealed = 0 AND NEW.sealed = 1 AND NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN
  SELECT RAISE(ABORT, 'ERR_NO_RECEIPT') WHERE NOT EXISTS (SELECT 1 FROM receipts WHERE payment_id = NEW.id);
END;
--;;
-- إلغاء الدفعة يلغي سندها، وإلغاء السند يعكس أثره على الرصيد الدائن، في العملية نفسها.
CREATE TRIGGER trg_payment_void_receipt AFTER UPDATE OF voided ON payments
WHEN OLD.voided = 0 AND NEW.voided = 1 AND NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN
  UPDATE receipts SET voided = 1, void_reason = NEW.void_reason, voided_at = NEW.voided_at,
    voided_by = ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم')
  WHERE payment_id = NEW.id;
END;
--;;
CREATE TRIGGER trg_receipt_void_credit AFTER UPDATE OF voided ON receipts
WHEN OLD.voided = 0 AND NEW.voided = 1 AND NEW.credit_fils <> 0 AND NOT EXISTS (SELECT 1 FROM app_meta WHERE key = 'restoring')
BEGIN
  INSERT INTO credit_entries(competition_id, receipt_id, event, amount_fils, reason, created_at)
  VALUES (NEW.competition_id, NEW.id, 'credit_reversed', -NEW.credit_fils, NEW.void_reason,
          strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'));
END;
--;;
CREATE TRIGGER trg_audit_credit AFTER INSERT ON credit_entries
WHEN NOT EXISTS (SELECT 1 FROM app_meta WHERE key IN ('restoring', 'seeding'))
BEGIN
  INSERT INTO audit_log(at, actor, entity, entity_id, action, title, changes)
  VALUES (strftime('%Y-%m-%dT%H:%M:%S', 'now', 'localtime'),
          ifnull((SELECT value FROM app_meta WHERE key = 'actor'), 'المستخدم'), 'credit', NEW.receipt_id,
          CASE WHEN NEW.event = 'credit_reversed' THEN 'delete' WHEN NEW.event = 'credit_added' THEN 'add' ELSE 'edit' END,
          CASE NEW.event WHEN 'credit_added' THEN 'إضافة ' WHEN 'credit_used' THEN 'صرف ' WHEN 'credit_refunded' THEN 'رد ' ELSE 'عكس ' END
            || printf('%.3f د.ب', abs(NEW.amount_fils) / 1000.0) || ' · '
            || ifnull((SELECT name FROM competitions WHERE id = NEW.competition_id), ''),
          NEW.reason);
END;
--;;
-- الإلغاء والتصحيح صار إذناً مستقلاً. من كان يملك إذن المالية كان يلغي، فيبقى له.
UPDATE app_users SET permissions = permissions || ',reverse'
WHERE ',' || permissions || ',' LIKE '%,finance,%';
