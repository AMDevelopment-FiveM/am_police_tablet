CREATE TABLE IF NOT EXISTS police_tablet_career_roles (
 group_name VARCHAR(40) NOT NULL,
 role_key VARCHAR(64) COLLATE utf8mb4_bin NOT NULL,
 title VARCHAR(120) NOT NULL,
 PRIMARY KEY (group_name, role_key)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
CREATE TABLE IF NOT EXISTS police_tablet_career_grants (
 group_name VARCHAR(40) NOT NULL,
 character_id VARCHAR(100) COLLATE utf8mb4_bin NOT NULL,
 role_key VARCHAR(64) COLLATE utf8mb4_bin NOT NULL,
 allowed TINYINT NOT NULL,
 PRIMARY KEY (group_name, character_id, role_key)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
CREATE TABLE IF NOT EXISTS police_tablet_career_templates (
 id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
 group_name VARCHAR(40) NOT NULL,
 title VARCHAR(150) NOT NULL,
 payload TEXT NOT NULL,
 active TINYINT NOT NULL DEFAULT 1,
 revision INT UNSIGNED NOT NULL DEFAULT 1,
 INDEX career_template_group (group_name,active,id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
CREATE TABLE IF NOT EXISTS police_tablet_career_applications (
 id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
 group_name VARCHAR(40) NOT NULL,
 template_id INT UNSIGNED NOT NULL,
 character_id VARCHAR(100) COLLATE utf8mb4_bin NOT NULL,
 character_name VARCHAR(120) NOT NULL,
 status VARCHAR(16) NOT NULL DEFAULT 'pending',
 payload TEXT NOT NULL,
 granted_role VARCHAR(64) COLLATE utf8mb4_bin DEFAULT NULL,
 revision INT UNSIGNED NOT NULL DEFAULT 1,
 notified_at DATETIME DEFAULT NULL,
 updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
 UNIQUE KEY career_unique_application (template_id,character_id),
 INDEX career_inbox (character_id,status,notified_at,id),
 INDEX career_queue (group_name,status,id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
