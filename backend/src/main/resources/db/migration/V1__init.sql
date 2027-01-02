CREATE TABLE language_code (
    code VARCHAR(2) PRIMARY KEY CHECK (code IN ('en', 'de', 'ru'))
);

INSERT INTO language_code (code) VALUES ('en'), ('de'), ('ru');
