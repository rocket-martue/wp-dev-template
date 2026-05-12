##
# WordPress Dev Container
# PHP (デフォルト 8.3) + WP-CLI + Composer + Node.js (LTS) + Claude Code
# PHP_VERSION は docker-compose.yml の build.args / .env で上書き可能
##
FROM mcr.microsoft.com/devcontainers/base:ubuntu-24.04

ARG PHP_VERSION=8.3
ARG NODE_VERSION=22

# Avoid prompts during package installation
ENV DEBIAN_FRONTEND=noninteractive

# -------------------------------------------------------
# System packages + PHP
# -------------------------------------------------------
RUN apt-get update && apt-get install -y --no-install-recommends \
    software-properties-common \
    && add-apt-repository ppa:ondrej/php -y \
    && apt-get update && apt-get install -y --no-install-recommends \
    # PHP + extensions (WordPress requirements)
    php${PHP_VERSION} \
    php${PHP_VERSION}-cli \
    php${PHP_VERSION}-common \
    php${PHP_VERSION}-curl \
    php${PHP_VERSION}-dom \
    php${PHP_VERSION}-gd \
    php${PHP_VERSION}-iconv \
    php${PHP_VERSION}-intl \
    php${PHP_VERSION}-mbstring \
    php${PHP_VERSION}-mysql \
    php${PHP_VERSION}-xml \
    php${PHP_VERSION}-zip \
    php${PHP_VERSION}-imagick \
    # Build tools
    git \
    curl \
    unzip \
    jq \
    less \
    default-mysql-client \
    # Clean up
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# -------------------------------------------------------
# Composer
# -------------------------------------------------------
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

# -------------------------------------------------------
# WP-CLI
# -------------------------------------------------------
RUN curl -o /usr/local/bin/wp https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar \
    && chmod +x /usr/local/bin/wp

# -------------------------------------------------------
# Node.js (for build tools / Claude Code)
# -------------------------------------------------------
RUN curl -fsSL https://deb.nodesource.com/setup_${NODE_VERSION}.x | bash - \
    && apt-get install -y nodejs \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# -------------------------------------------------------
# Claude Code
# -------------------------------------------------------
RUN npm install -g @anthropic-ai/claude-code

# -------------------------------------------------------
# WPCS (WordPress Coding Standards) via Composer
# -------------------------------------------------------
USER vscode
RUN composer global config allow-plugins.dealerdirect/phpcodesniffer-composer-installer true \
    && composer global require --dev \
    squizlabs/php_codesniffer:"^3.0" \
    wp-coding-standards/wpcs:"^3.0" \
    phpcompatibility/phpcompatibility-wp:"*" \
    dealerdirect/phpcodesniffer-composer-installer:"^1.0"

# Composer global bin to PATH
ENV PATH="/home/vscode/.composer/vendor/bin:${PATH}"

WORKDIR /workspace
