CREATE TABLE IF NOT EXISTS police_tablet_training (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    group_name VARCHAR(80) NOT NULL,
    target_id VARCHAR(100) COLLATE utf8mb4_bin NULL,
    target_name VARCHAR(120) NULL,
    title VARCHAR(120) NOT NULL,
    details TEXT NOT NULL,
    location VARCHAR(160) NOT NULL,
    scheduled_at BIGINT UNSIGNED NOT NULL,
    creator_id VARCHAR(100) COLLATE utf8mb4_bin NOT NULL,
    creator_name VARCHAR(120) NOT NULL,
    status VARCHAR(16) NOT NULL DEFAULT 'scheduled',
    revision INT UNSIGNED NOT NULL DEFAULT 1,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY training_group_time (group_name, scheduled_at),
    KEY training_target (group_name, target_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
