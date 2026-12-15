-- Speeds up paginated transaction history and the AI assistant recent-5 lookup.
CREATE INDEX idx_transactions_account_time ON transactions (account_id, created_at);
