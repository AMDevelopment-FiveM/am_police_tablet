CREATE TABLE IF NOT EXISTS police_tablet_education (
 group_name VARCHAR(40) NOT NULL,
 student_id VARCHAR(100) COLLATE utf8mb4_bin NOT NULL,
 student_name VARCHAR(140) NOT NULL,
 modules LONGTEXT NOT NULL,
 exam_status VARCHAR(16) NOT NULL DEFAULT 'pending',
 exam_note VARCHAR(900) NOT NULL DEFAULT '',
 exam_actor VARCHAR(140) NOT NULL DEFAULT '',
 exam_epoch BIGINT UNSIGNED NOT NULL DEFAULT 0,
 attempt_count INT UNSIGNED NOT NULL DEFAULT 0,
 graduation_token CHAR(36) DEFAULT NULL,
 certificate_id INT UNSIGNED DEFAULT NULL,
 revision INT UNSIGNED NOT NULL DEFAULT 1,
 updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
 PRIMARY KEY (group_name,student_id),
 INDEX education_roster (group_name,updated_at,student_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
