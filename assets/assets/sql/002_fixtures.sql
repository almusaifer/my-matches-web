-- النتيجة وربط مباراة المستخدم بمباراة المصدر الخارجي
ALTER TABLE matches ADD COLUMN home_score INTEGER CHECK (home_score IS NULL OR (typeof(home_score) = 'integer' AND home_score >= 0));
--;;
ALTER TABLE matches ADD COLUMN away_score INTEGER CHECK (away_score IS NULL OR (typeof(away_score) = 'integer' AND away_score >= 0));
--;;
ALTER TABLE matches ADD COLUMN fixture_id TEXT;
--;;
-- مباراة المصدر الواحدة لا تُضاف مرتين
CREATE UNIQUE INDEX idx_matches_fixture ON matches(fixture_id) WHERE fixture_id IS NOT NULL;
--;;
-- آخر بيانات صحيحة من المصدر، للعرض دون إنترنت. لا تدخل في أي حساب مالي ولا في النسخ الاحتياطية.
CREATE TABLE fixtures (
  id             TEXT PRIMARY KEY NOT NULL,
  competition_id TEXT REFERENCES competitions(id),
  season         TEXT NOT NULL DEFAULT '',
  round          INTEGER,
  home_club_id   TEXT REFERENCES clubs(id),
  away_club_id   TEXT REFERENCES clubs(id),
  home_name      TEXT NOT NULL,
  away_name      TEXT NOT NULL,
  match_date     TEXT NOT NULL CHECK (match_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
  match_time     TEXT CHECK (match_time IS NULL OR match_time GLOB '[0-2][0-9]:[0-5][0-9]'),
  venue          TEXT NOT NULL DEFAULT '',
  status         TEXT NOT NULL CHECK (status IN ('scheduled','live','finished','postponed','cancelled')),
  home_score     INTEGER,
  away_score     INTEGER,
  updated_at     TEXT NOT NULL
);
--;;
CREATE INDEX idx_fixtures_date ON fixtures(match_date);
