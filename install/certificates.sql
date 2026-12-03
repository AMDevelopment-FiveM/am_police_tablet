CREATE TABLE IF NOT EXISTS police_tablet_cert_templates (
 id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
 group_name VARCHAR(40) NOT NULL,
 title VARCHAR(120) NOT NULL,
 subtitle VARCHAR(150) NOT NULL DEFAULT '',
 body TEXT NOT NULL,
 theme VARCHAR(24) NOT NULL,
 badge VARCHAR(24) NOT NULL,
 validity_days SMALLINT UNSIGNED NOT NULL DEFAULT 0,
 active TINYINT UNSIGNED NOT NULL DEFAULT 1,
 revision INT UNSIGNED NOT NULL DEFAULT 1,
 created_by VARCHAR(100) NOT NULL,
 updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
 INDEX cert_templates_group (group_name, active)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS police_tablet_cert_awards (
 id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
 group_name VARCHAR(40) NOT NULL,
 template_id INT UNSIGNED NOT NULL,
 holder_id VARCHAR(100) COLLATE utf8mb4_bin NOT NULL,
 holder_name VARCHAR(140) NOT NULL,
 issuer_name VARCHAR(140) NOT NULL,
 issuer_id VARCHAR(100) NOT NULL,
 design TEXT NOT NULL,
 note VARCHAR(350) NOT NULL DEFAULT '',
 issued_epoch BIGINT UNSIGNED NOT NULL,
 expires_epoch BIGINT UNSIGNED NOT NULL DEFAULT 0,
 revoked_epoch BIGINT UNSIGNED NOT NULL DEFAULT 0,
 revoked_by VARCHAR(100) NOT NULL DEFAULT '',
 revoke_reason VARCHAR(350) NOT NULL DEFAULT '',
 INDEX cert_awards_holder (group_name, holder_id, template_id),
 INDEX cert_awards_template (group_name, template_id, revoked_epoch)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
