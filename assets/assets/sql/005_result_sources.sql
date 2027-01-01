-- مصدر النتيجة (فارغ: أدخلها المستخدم بيده)، وملاحظتها مثل ركلات الترجيح
ALTER TABLE league_results ADD COLUMN source TEXT NOT NULL DEFAULT '';
--;;
ALTER TABLE league_results ADD COLUMN note TEXT NOT NULL DEFAULT '';
