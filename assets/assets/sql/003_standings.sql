-- حالة المباراة الجارية كما وصلت من المصدر، ووقت آخر تأكيد لها
ALTER TABLE fixtures ADD COLUMN phase TEXT NOT NULL DEFAULT '';
--;;
ALTER TABLE fixtures ADD COLUMN minute INTEGER;
--;;
ALTER TABLE fixtures ADD COLUMN seen_at TEXT;
--;;
CREATE INDEX idx_fixtures_league ON fixtures(competition_id, season, status);
--;;
-- نتائج يدخلها المستخدم لدوري لا يغطيه المصدر، لحساب ترتيبه فقط. لا علاقة لها بالمستحقات.
CREATE TABLE league_results (
  id             TEXT PRIMARY KEY NOT NULL,
  competition_id TEXT NOT NULL REFERENCES competitions(id) ON DELETE RESTRICT,
  season         TEXT NOT NULL DEFAULT '',
  home_club_id   TEXT NOT NULL REFERENCES clubs(id) ON DELETE RESTRICT,
  away_club_id   TEXT NOT NULL REFERENCES clubs(id) ON DELETE RESTRICT,
  match_date     TEXT NOT NULL CHECK (match_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
  home_score     INTEGER NOT NULL CHECK (typeof(home_score) = 'integer' AND home_score >= 0),
  away_score     INTEGER NOT NULL CHECK (typeof(away_score) = 'integer' AND away_score >= 0),
  created_at     TEXT NOT NULL,
  updated_at     TEXT NOT NULL,
  CHECK (home_club_id <> away_club_id)
);
--;;
-- المباراة نفسها لا تُحتسب مرتين
CREATE UNIQUE INDEX idx_league_results_match
  ON league_results(competition_id, season, home_club_id, away_club_id, match_date);
