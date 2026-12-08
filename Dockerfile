FROM php:8.5-apache

# System dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    libpng-dev libjpeg-dev libfreetype6-dev \
    python3 python3-pip python3-venv ffmpeg curl cron unzip dos2unix \
    && rm -rf /var/lib/apt/lists/*

# PHP extensions (gd, pdo_mysql, mysqli - others are already bundled)
RUN docker-php-ext-configure gd --with-freetype --with-jpeg \
    && docker-php-ext-install gd pdo pdo_mysql mysqli

# Composer
RUN curl -sS https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer

# Python tools (use venv to avoid --break-system-packages issues)
RUN python3 -m venv /opt/ytdlp \
    && /opt/ytdlp/bin/pip install yt-dlp ytmusicapi musicxmatch-api \
    && ln -s /opt/ytdlp/bin/yt-dlp /usr/local/bin/yt-dlp \
    && ln -s /opt/ytdlp/bin/python3 /usr/local/bin/python3-venv

# Apache rewrite module
RUN a2enmod rewrite

WORKDIR /app
ARG CACHEBUST=1
COPY . /app/

# Fix CRLF and permissions
RUN dos2unix /app/scripts/*.php /app/scripts/*.sh \
    && chmod +x /app/scripts/*.php /app/scripts/*.sh

# Install PHP dependencies (phpseclib, etc.) — preserves vendor/getid3 placed manually
RUN cd /app && composer install --no-dev --no-interaction --no-progress --optimize-autoloader

# Apache config: DocumentRoot = /app/public
RUN sed -i 's|/var/www/html|/app/public|g' /etc/apache2/sites-available/000-default.conf \
    && printf '<Directory /app/public>\n  AllowOverride All\n  Require all granted\n</Directory>\n' \
    >> /etc/apache2/apache2.conf

# mod_headers : les règles de cache de l'app web (voir public/.htaccess).
# Activé ICI, après le COPY, et non avec rewrite plus haut : le poser là-haut
# invaliderait le cache de toutes les couches suivantes, et chaque build
# retéléchargerait les dépendances (yt-dlp, ytmusicapi…) en changeant leurs
# versions au passage.
RUN a2enmod headers

# php.ini overrides
RUN printf "upload_max_filesize=50M\npost_max_size=50M\nmemory_limit=256M\nmax_execution_time=3600\ndisplay_errors=Off\nlog_errors=On\n" \
    > /usr/local/etc/php/conf.d/gullify.ini

# Data directories
RUN mkdir -p /app/data/cache /app/data/logs /app/data/downloads /app/data/karaoke \
    && chown -R www-data:www-data /app/data

# Make scripts executable and readable by www-data
RUN chmod 755 /app/scripts/*.sh /app/scripts/*.php

# Cron job for download queue processing
# NOTE: cron.d files MUST end with a newline, and need PATH for yt-dlp/php
RUN printf 'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin\n* * * * * www-data /app/scripts/process-queue.sh >> /app/data/logs/queue.log 2>&1\n' \
    > /etc/cron.d/gullify-queue \
    && chmod 0644 /etc/cron.d/gullify-queue

# Nouveautés : les sorties récentes des artistes déjà en bibliothèque. Un
# balayage complet coûte ~1 s par artiste, soit une vingtaine de minutes — d'où
# la nuit, une fois par jour, plutôt qu'à la demande dans une requête web.
RUN printf 'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin\n17 4 * * * www-data /usr/local/bin/php /app/scripts/refresh-new-releases.php --full >> /app/data/logs/new-releases.log 2>&1\n' \
    > /etc/cron.d/gullify-new-releases \
    && chmod 0644 /etc/cron.d/gullify-new-releases

# Pour toi : profil de goûts, artistes similaires (Last.fm ou YouTube Music),
# mix et découvertes. À basse priorité. Le conteneur vit en UTC : 8 h 40 UTC,
# c'est 3 h 40 ou 4 h 40 au Québec — la maison dort, la musique aussi.
RUN printf 'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin\n40 8 * * * www-data nice -n 19 /usr/local/bin/php /app/scripts/analyser-gouts.php >> /app/data/logs/gouts.log 2>&1\n' \
    > /etc/cron.d/gullify-gouts \
    && chmod 0644 /etc/cron.d/gullify-gouts

# Livres audio : le catalogue LibriVox (API lente, ~20 min), refait chaque
# dimanche à 9 h 20 UTC — la nuit au Québec.
RUN printf 'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin\n20 9 * * 0 www-data nice -n 19 /usr/local/bin/php /app/scripts/librivox-catalogue.php >> /app/data/logs/librivox.log 2>&1\n' \
    > /etc/cron.d/gullify-librivox \
    && chmod 0644 /etc/cron.d/gullify-librivox

# Startup script: fix permissions, line endings, update yt-dlp, start cron,
# then apache. Le script vit dans start.sh à la racine (copié par le COPY
# ci-dessus) et non dans scripts/ : start.sh lance `dos2unix /app/scripts/*.sh`
# et réécrirait le fichier que bash est en train de lire.
RUN dos2unix /app/start.sh && chmod +x /app/start.sh

# La version du serveur n'est pas écrite ici : elle vit dans le fichier
# VERSION à la racine du dépôt, que le COPY plus haut a déjà posé en
# /app/VERSION. C'est volontaire — tant qu'elle arrivait par --build-arg, une
# construction qui oubliait de le passer donnait un serveur sans âge, et la
# carte de mise à jour accusait le dépôt d'images de ne pas répondre.
#
# Le serveur a sa propre numérotation, par date (voir VERSION) : il n'évolue
# pas au rythme de l'app, et ses numéros ne doivent pas se confondre avec les
# siens.

EXPOSE 80
# start-period : le démarrage met yt-dlp à jour avant de lancer apache.
HEALTHCHECK --interval=30s --start-period=240s CMD curl -sf http://localhost/ || exit 1
CMD ["/app/start.sh"]
