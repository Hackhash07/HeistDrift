CREATE TABLE rooms (code TEXT PRIMARY KEY, host TEXT NOT NULL, created INTEGER NOT NULL, max_players INTEGER NOT NULL, round_seconds INTEGER NOT NULL, score_limit INTEGER NOT NULL, started INTEGER NOT NULL DEFAULT 0);
--> statement-breakpoint
CREATE TABLE players (code TEXT NOT NULL, id TEXT NOT NULL, token_hash TEXT NOT NULL, name TEXT NOT NULL, seen INTEGER NOT NULL, created INTEGER NOT NULL, PRIMARY KEY (code,id), FOREIGN KEY(code) REFERENCES rooms(code) ON DELETE CASCADE);
--> statement-breakpoint
CREATE INDEX players_seen ON players(code,seen);
--> statement-breakpoint
CREATE TABLE signals (id INTEGER PRIMARY KEY AUTOINCREMENT, code TEXT NOT NULL, sender TEXT NOT NULL, recipient TEXT NOT NULL, type TEXT NOT NULL, payload TEXT NOT NULL, created INTEGER NOT NULL, FOREIGN KEY(code) REFERENCES rooms(code) ON DELETE CASCADE);
--> statement-breakpoint
CREATE INDEX signals_inbox ON signals(code,recipient,id);
--> statement-breakpoint
CREATE INDEX signals_created ON signals(created);
