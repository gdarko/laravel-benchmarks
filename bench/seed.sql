-- Identical fixture data for both apps. Each framework creates its own schema with its own
-- migrations; this fills users and posts with the same deterministic rows afterwards.
TRUNCATE posts, users RESTART IDENTITY CASCADE;

INSERT INTO users (name, email, email_verified_at, password, created_at, updated_at)
SELECT
    'User ' || g,
    'user' || g || '@example.com',
    timestamp '2026-01-01 00:00:00',
    '$2y$12$abcdefghijklmnopqrstuuJ6v0Qv1bq3m4o5n6p7q8r9s0t1u2v3w',
    timestamp '2026-01-01 00:00:00',
    timestamp '2026-01-01 00:00:00'
FROM generate_series(1, 1000) AS g;

INSERT INTO posts (user_id, title, body, votes, published_at, created_at, updated_at)
SELECT
    1 + (g * 7919) % 1000,
    'Post number ' || g || ': notes on building things',
    repeat('Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor. ', 6),
    g % 500,
    timestamp '2026-01-01 00:00:00' + g * interval '1 minute',
    timestamp '2026-01-01 00:00:00' + g * interval '1 minute',
    timestamp '2026-01-01 00:00:00' + g * interval '1 minute'
FROM generate_series(1, 10000) AS g;

ANALYZE users;
ANALYZE posts;
