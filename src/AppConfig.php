<?php
/**
 * Gullify - Centralized Configuration
 *
 * Loads .env file and provides access to all configuration values.
 * Replaces all hardcoded paths and credentials throughout the application.
 */
class AppConfig {
    private static ?AppConfig $instance = null;
    private array $config = [];
    private string $envPath;

    private function __construct() {
        $this->envPath = dirname(__DIR__) . '/.env';
        $this->loadDefaults();
        $this->loadEnv();
        $this->loadEnvironmentVariables();
    }

    public static function getInstance(): self {
        if (self::$instance === null) {
            self::$instance = new self();
        }
        return self::$instance;
    }

    /**
     * Get a config value using dot notation: AppConfig::get('mysql.host')
     */
    public static function get(string $key, mixed $default = null): mixed {
        $instance = self::getInstance();
        return $instance->config[$key] ?? $default;
    }

    /**
     * Check if setup wizard has been completed
     */
    public static function isSetupDone(): bool {
        return filter_var(self::get('setup_done', false), FILTER_VALIDATE_BOOLEAN);
    }

    /**
     * Get PDO connection to MySQL
     */
    public static function getDB(): PDO {
        static $db = null;
        if ($db === null) {
            $dsn = sprintf(
                'mysql:host=%s;port=%s;dbname=%s;charset=utf8mb4',
                self::get('mysql.host'),
                self::get('mysql.port'),
                self::get('mysql.database')
            );
            $db = new PDO($dsn, self::get('mysql.user'), self::get('mysql.password'), [
                PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
                PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
                PDO::ATTR_EMULATE_PREPARES => false,
            ]);
            self::runMigrations($db);
        }
        return $db;
    }

    /**
     * Run schema migrations automatically on first connection.
     * Checks INFORMATION_SCHEMA before each ALTER to stay compatible with MySQL
     * (MySQL does not support ADD COLUMN IF NOT EXISTS unlike MariaDB).
     */
    private static function runMigrations(PDO $db): void {
        $dbName = self::get('mysql.database');

        // Fetch existing columns for the users table
        try {
            $stmt = $db->prepare(
                "SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
                 WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'users'"
            );
            $stmt->execute([$dbName]);
            $existing = array_column($stmt->fetchAll(PDO::FETCH_ASSOC), 'COLUMN_NAME');
        } catch (PDOException $e) {
            return; // users table does not exist yet (fresh setup wizard)
        }

        // Column name => ALTER TABLE statement to add it
        $columns = [
            'storage_type'  => "ALTER TABLE users ADD COLUMN storage_type ENUM('local','sftp') NOT NULL DEFAULT 'local' AFTER music_directory",
            'sftp_host'     => "ALTER TABLE users ADD COLUMN sftp_host VARCHAR(255) NULL AFTER storage_type",
            'sftp_port'     => "ALTER TABLE users ADD COLUMN sftp_port SMALLINT UNSIGNED NOT NULL DEFAULT 22 AFTER sftp_host",
            'sftp_user'     => "ALTER TABLE users ADD COLUMN sftp_user VARCHAR(100) NULL AFTER sftp_port",
            'sftp_password' => "ALTER TABLE users ADD COLUMN sftp_password VARCHAR(512) NULL AFTER sftp_user",
            'sftp_path'     => "ALTER TABLE users ADD COLUMN sftp_path VARCHAR(255) NULL AFTER sftp_password",
            // Mot de passe temporaire posé par « Ma maison » : la personne doit
            // en choisir un autre avant de se servir de l'app.
            'must_change_password' => "ALTER TABLE users ADD COLUMN must_change_password TINYINT(1) NOT NULL DEFAULT 0",
            // Comptes de la maison (CONTRAT-COMPTES.md) : le compte de Comptes
            // auquel ce compte local est relié, et son courriel recopié.
            'compte_id'     => "ALTER TABLE users ADD COLUMN compte_id VARCHAR(64) NULL UNIQUE",
            'email'         => "ALTER TABLE users ADD COLUMN email VARCHAR(255) NULL",
            // Mot de passe d'application Subsonic (en clair : le protocole l'exige).
            'subsonic_password' => "ALTER TABLE users ADD COLUMN subsonic_password VARCHAR(255) DEFAULT NULL",
            // Maisons amies (GulliOS 1.49) : la personne montre sa musique aux maisons amies.
            'partage_amies' => "ALTER TABLE users ADD COLUMN partage_amies TINYINT(1) NOT NULL DEFAULT 0",
        ];

        foreach ($columns as $col => $sql) {
            if (!in_array($col, $existing)) {
                try {
                    $db->exec($sql);
                } catch (PDOException $e) {
                    // ignore — e.g. race condition on concurrent boot
                }
            }
        }

        // « Tes artistes » (serveur 1.15.0) : d'où pousse un artiste choisi —
        // la bulle depuis laquelle on l'a aimé —, pour garder l'arbre d'une
        // visite à l'autre. La table naît avec Gouts::assurerTables : absente,
        // rien à faire.
        try {
            $stmt = $db->prepare(
                "SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
                 WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'gouts_choix'"
            );
            $stmt->execute([$dbName]);
            $existing = array_column($stmt->fetchAll(PDO::FETCH_ASSOC), 'COLUMN_NAME');
            if ($existing !== [] && !in_array('parent_cle', $existing)) {
                $db->exec("ALTER TABLE gouts_choix ADD COLUMN parent_cle VARCHAR(191) NULL AFTER image");
            }
        } catch (PDOException $e) {
            // ignore — e.g. race condition on concurrent boot
        }

        // Plusieurs genres et une origine par artiste (serveur 1.20.0) : voir
        // src/ArtisteGenres.php. La table naît ici, et recopie le genre déjà
        // posé comme genre principal.
        try {
            $stmt = $db->prepare(
                "SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
                 WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'artists'"
            );
            $stmt->execute([$dbName]);
            $existing = array_column($stmt->fetchAll(PDO::FETCH_ASSOC), 'COLUMN_NAME');
        } catch (PDOException $e) {
            $existing = [];
        }
        if ($existing !== []) {
            $columns = [
                'origine'          => "ALTER TABLE artists ADD COLUMN origine VARCHAR(60) NULL, ADD INDEX idx_artists_origine (origine)",
                'genres_manuel'    => "ALTER TABLE artists ADD COLUMN genres_manuel TINYINT(1) NOT NULL DEFAULT 0",
                'origine_manuelle' => "ALTER TABLE artists ADD COLUMN origine_manuelle TINYINT(1) NOT NULL DEFAULT 0",
                'genres_analyse'   => "ALTER TABLE artists ADD COLUMN genres_analyse DATETIME NULL",
            ];
            foreach ($columns as $col => $sql) {
                if (!in_array($col, $existing)) {
                    try {
                        $db->exec($sql);
                    } catch (PDOException $e) {
                        // ignore — e.g. race condition on concurrent boot
                    }
                }
            }
            try {
                require_once __DIR__ . '/ArtisteGenres.php';
                ArtisteGenres::assurerTable($db);
            } catch (Throwable $e) {
                // ignore — la table sera retentée au prochain démarrage
            }
        }

        // Écoutes (Pour toi, serveur 1.11.0) : le saut volontaire (bouton
        // « suivant ») et d'où venait le titre (mix, lecture automatique…),
        // que le profil de goûts lit pour peser chaque écoute.
        try {
            $stmt = $db->prepare(
                "SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
                 WHERE TABLE_SCHEMA = ? AND TABLE_NAME = 'play_history'"
            );
            $stmt->execute([$dbName]);
            $existing = array_column($stmt->fetchAll(PDO::FETCH_ASSOC), 'COLUMN_NAME');
        } catch (PDOException $e) {
            $existing = [];
        }
        if ($existing !== []) {
            $columns = [
                'skipped' => "ALTER TABLE play_history ADD COLUMN skipped TINYINT(1) NULL DEFAULT NULL",
                'origin'  => "ALTER TABLE play_history ADD COLUMN origin VARCHAR(40) NULL",
            ];
            foreach ($columns as $col => $sql) {
                if (!in_array($col, $existing)) {
                    try {
                        $db->exec($sql);
                    } catch (PDOException $e) {
                        // ignore — e.g. race condition on concurrent boot
                    }
                }
            }
        }

        // Livres audio (serveur 1.26.0) : livres, pistes, chapitres, progression.
        try {
            require_once __DIR__ . '/Livres.php';
            Livres::assurerTables($db);
        } catch (Throwable $e) {
            // ignore — retenté au prochain démarrage (et par Livres à l'usage)
        }
    }

    /**
     * Get the base path where music files are stored
     */
    public static function getMusicBasePath(): string {
        return rtrim(self::get('music.base_path', '/music'), '/');
    }

    /**
     * Le chemin de la musique sur la machine, celui qu'on montre et qu'on
     * laisse choisir. À défaut (installation sans Docker, ou .env muet), c'est
     * le chemin interne : il est alors le vrai.
     */
    public static function getMusicHostPath(): string {
        $host = trim(self::get('music.host_path', ''));
        return $host === '' ? self::getMusicBasePath() : rtrim($host, '/');
    }

    /**
     * Get the data directory path (cache, logs, downloads)
     */
    public static function getDataPath(): string {
        return rtrim(self::get('data.path', dirname(__DIR__) . '/data'), '/');
    }

    /**
     * Get path to the vendor directory
     */
    public static function getVendorPath(): string {
        return dirname(__DIR__) . '/vendor';
    }

    /**
     * Get path to the python scripts directory
     */
    public static function getPythonPath(): string {
        return dirname(__DIR__) . '/python';
    }

    /**
     * Get path to the src directory
     */
    public static function getSrcPath(): string {
        return dirname(__DIR__) . '/src';
    }

    /**
     * Get the app root directory
     */
    public static function getAppRoot(): string {
        return dirname(__DIR__);
    }

    /**
     * Get the public directory
     */
    public static function getPublicPath(): string {
        return dirname(__DIR__) . '/public';
    }

    /**
     * Update a key in the .env file
     */
    public static function updateEnv(string $key, string $value): bool {
        $instance = self::getInstance();
        $envFile = $instance->envPath;

        if (!file_exists($envFile)) {
            // Create from example
            $examplePath = dirname(__DIR__) . '/.env.example';
            if (file_exists($examplePath)) {
                copy($examplePath, $envFile);
            } else {
                file_put_contents($envFile, '');
            }
        }

        $content = file_get_contents($envFile);
        $pattern = '/^' . preg_quote($key, '/') . '=.*/m';

        if (preg_match($pattern, $content)) {
            $content = preg_replace($pattern, $key . '=' . $value, $content);
        } else {
            $content .= "\n" . $key . '=' . $value;
        }

        $result = file_put_contents($envFile, $content);

        // Reload config
        if ($result !== false) {
            self::$instance = null; // Force reload
        }

        return $result !== false;
    }

    /**
     * Get the application secret used for encrypting sensitive data (e.g. SFTP passwords).
     * Reads APP_SECRET from config/env. Falls back to a derived constant if not set.
     */
    public static function getSecret(): string {
        $secret = self::get('app.secret', '');
        if (!empty($secret)) {
            return $secret;
        }
        // Fallback: derive from DB credentials (not ideal, but ensures a usable key)
        return hash('sha256', self::get('mysql.password', 'gullify') . self::get('mysql.database', 'gullify'));
    }

    private function loadDefaults(): void {
        $this->config = [
            'setup_done' => 'false',
            'mysql.host' => 'localhost',
            'mysql.port' => '3306',
            'mysql.database' => 'gullify',
            'mysql.user' => 'gullify',
            'mysql.password' => 'changeme',
            'music.base_path' => '/music',
            // Le chemin du dossier de musique SUR LA MACHINE, tel que le
            // montage Docker le voit (MUSIC_HOST_PATH du .env). Le conteneur,
            // lui, ne connaît que 'music.base_path' — mais c'est l'autre qu'on
            // montre aux gens : « /music/Maxime » ne mène nulle part chez eux.
            'music.host_path' => '',
            'data.path' => dirname(__DIR__) . '/data',
            'app.url' => 'http://localhost:8080',
            'app.debug' => 'false',
            'app.secret' => '',
            'lastfm.api_key' => '',
            'ia.url' => '',
            'ia.cle' => '',
            'ia.modele' => '',
            // Service d'inscription : éteint partout sauf sur le serveur central.
            'role' => 'personnel',
            'registry.domain' => '',
            'registry.gullios_cle' => '',
            'registry.dns' => 'fictif',
            'registry.ionos_key' => '',
            'mail.driver' => 'journal',
            'mail.from' => 'GulliFY <bonjour@gullify.app>',
            'mail.smtp_host' => 'smtp.ionos.com',
            'mail.smtp_port' => '587',
            'mail.smtp_user' => '',
            'mail.smtp_password' => '',
            'mail.http_url' => '',
            'mail.http_token' => '',
            'mail.log' => '',
        ];
    }

    private function loadEnv(): void {
        if (!file_exists($this->envPath)) {
            return;
        }

        $lines = file($this->envPath, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES);
        foreach ($lines as $line) {
            $line = trim($line);
            if ($line === '' || str_starts_with($line, '#')) {
                continue;
            }

            $eqPos = strpos($line, '=');
            if ($eqPos === false) {
                continue;
            }

            $key = trim(substr($line, 0, $eqPos));
            $value = trim(substr($line, $eqPos + 1));

            // Remove surrounding quotes
            if ((str_starts_with($value, '"') && str_ends_with($value, '"')) ||
                (str_starts_with($value, "'") && str_ends_with($value, "'"))) {
                $value = substr($value, 1, -1);
            }

            $this->mapEnvToConfig($key, $value);
        }
    }

    /**
     * Also load from actual environment variables (Docker sets these)
     */
    private function loadEnvironmentVariables(): void {
        $envMap = [
            'GULLIFY_SETUP_DONE' => 'setup_done',
            'MYSQL_HOST' => 'mysql.host',
            'MYSQL_PORT' => 'mysql.port',
            'MYSQL_DATABASE' => 'mysql.database',
            'MYSQL_USER' => 'mysql.user',
            'MYSQL_PASSWORD' => 'mysql.password',
            'MUSIC_BASE_PATH' => 'music.base_path',
            'MUSIC_HOST_PATH' => 'music.host_path',
            'DATA_PATH' => 'data.path',
            'APP_URL' => 'app.url',
            'APP_DEBUG' => 'app.debug',
            'APP_SECRET' => 'app.secret',
            'LASTFM_API_KEY' => 'lastfm.api_key',
            // Pour toi : un modèle de langue facultatif (compatible OpenAI) qui
            // nomme les mix et écrit le portrait. Absent : textes faits maison.
            'IA_URL' => 'ia.url',
            'IA_CLE' => 'ia.cle',
            'IA_MODELE' => 'ia.modele',
            'GULLIFY_ANDROID_URL'     => 'apps.android.url',
            'GULLIFY_ANDROID_VERSION' => 'apps.android.version',
            // Le service d'inscription des serveurs (voir src/Registry.php).
            // Absent de la plupart des installations : seul le serveur central
            // de gullify.app distribue des sous-domaines.
            // « service » = gullify.app (la vitrine et le service d'inscription).
            // Partout ailleurs — c'est-à-dire chez les gens — le serveur est
            // PERSONNEL : sa racine est l'app, pas une page de présentation.
            'GULLIFY_ROLE'       => 'role',
            'REGISTRY_DOMAIN'    => 'registry.domain',
            'REGISTRY_DNS'       => 'registry.dns',
            'IONOS_API_KEY'      => 'registry.ionos_key',
            'GULLIOS_REGISTRE_CLE' => 'registry.gullios_cle',
            'MAIL_DRIVER'        => 'mail.driver',
            'MAIL_FROM'          => 'mail.from',
            'MAIL_SMTP_HOST'     => 'mail.smtp_host',
            'MAIL_SMTP_PORT'     => 'mail.smtp_port',
            'MAIL_SMTP_USER'     => 'mail.smtp_user',
            'MAIL_SMTP_PASSWORD' => 'mail.smtp_password',
            'MAIL_HTTP_URL'      => 'mail.http_url',
            'MAIL_HTTP_TOKEN'    => 'mail.http_token',
            // Le carnet d'idées. `IDEAS_RELAY` : où partent les idées écrites
            // ici (vide = elles restent chez soi). `IDEAS_INBOX_OWNER` : sur
            // le serveur qui les reçoit, le seul compte qui puisse les lire.
            'IDEAS_RELAY'        => 'ideas.relay',
            'IDEAS_INBOX_OWNER'  => 'ideas.inbox_owner',
            'MAIL_LOG'           => 'mail.log',
            // Les comptes de la maison (GulliOS, CONTRAT-COMPTES.md) : présents,
            // on se connecte par courriel via le service Comptes (src/Comptes.php).
            'COMPTES_URL'        => 'comptes.url',
            'COMPTES_JETON'      => 'comptes.jeton',
        ];

        foreach ($envMap as $envKey => $configKey) {
            $value = getenv($envKey);
            if ($value !== false) {
                $this->config[$configKey] = $value;
            }
        }
    }

    private function mapEnvToConfig(string $key, string $value): void {
        $map = [
            'GULLIFY_SETUP_DONE' => 'setup_done',
            'MYSQL_HOST' => 'mysql.host',
            'MYSQL_PORT' => 'mysql.port',
            'MYSQL_DATABASE' => 'mysql.database',
            'MYSQL_USER' => 'mysql.user',
            'MYSQL_PASSWORD' => 'mysql.password',
            'MUSIC_BASE_PATH' => 'music.base_path',
            'MUSIC_HOST_PATH' => 'music.host_path',
            'DATA_PATH' => 'data.path',
            'APP_URL' => 'app.url',
            'APP_DEBUG' => 'app.debug',
            'APP_SECRET' => 'app.secret',
            'LASTFM_API_KEY' => 'lastfm.api_key',
            // Pour toi : un modèle de langue facultatif (compatible OpenAI) qui
            // nomme les mix et écrit le portrait. Absent : textes faits maison.
            'IA_URL' => 'ia.url',
            'IA_CLE' => 'ia.cle',
            'IA_MODELE' => 'ia.modele',
            'GULLIFY_ANDROID_URL'     => 'apps.android.url',
            'GULLIFY_ANDROID_VERSION' => 'apps.android.version',
            // Le service d'inscription des serveurs (voir src/Registry.php).
            // Absent de la plupart des installations : seul le serveur central
            // de gullify.app distribue des sous-domaines.
            // « service » = gullify.app (la vitrine et le service d'inscription).
            // Partout ailleurs — c'est-à-dire chez les gens — le serveur est
            // PERSONNEL : sa racine est l'app, pas une page de présentation.
            'GULLIFY_ROLE'       => 'role',
            'REGISTRY_DOMAIN'    => 'registry.domain',
            'REGISTRY_DNS'       => 'registry.dns',
            'IONOS_API_KEY'      => 'registry.ionos_key',
            'GULLIOS_REGISTRE_CLE' => 'registry.gullios_cle',
            'MAIL_DRIVER'        => 'mail.driver',
            'MAIL_FROM'          => 'mail.from',
            'MAIL_SMTP_HOST'     => 'mail.smtp_host',
            'MAIL_SMTP_PORT'     => 'mail.smtp_port',
            'MAIL_SMTP_USER'     => 'mail.smtp_user',
            'MAIL_SMTP_PASSWORD' => 'mail.smtp_password',
            'MAIL_HTTP_URL'      => 'mail.http_url',
            'MAIL_HTTP_TOKEN'    => 'mail.http_token',
            // Le carnet d'idées. `IDEAS_RELAY` : où partent les idées écrites
            // ici (vide = elles restent chez soi). `IDEAS_INBOX_OWNER` : sur
            // le serveur qui les reçoit, le seul compte qui puisse les lire.
            'IDEAS_RELAY'        => 'ideas.relay',
            'IDEAS_INBOX_OWNER'  => 'ideas.inbox_owner',
            'MAIL_LOG'           => 'mail.log',
            // Les comptes de la maison (GulliOS, CONTRAT-COMPTES.md) : présents,
            // on se connecte par courriel via le service Comptes (src/Comptes.php).
            'COMPTES_URL'        => 'comptes.url',
            'COMPTES_JETON'      => 'comptes.jeton',
        ];

        if (isset($map[$key])) {
            $this->config[$map[$key]] = $value;
        }
    }
}
