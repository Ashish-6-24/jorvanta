# JORVANTA

JORVANTA is a server-rendered banking application foundation based on the
application in [`TrainWithShubham/AI-BankApp-DevOps`, branch `feat/gitops`](https://github.com/TrainWithShubham/AI-BankApp-DevOps/tree/feat/gitops).
It retains the original `com.example.bankapp` Java package structure and banking
flows, with JORVANTA branding and local configuration changes. The upstream MIT
license and copyright notice are preserved in [LICENSE](LICENSE).

This repository contains application code and local build/run files only. No
upstream Terraform, Kubernetes, Helm, ArgoCD, CI/CD, monitoring, or deployment
configuration is included.

## Application

- Java 21 and Spring Boot 3.4.13
- Spring MVC, Thymeleaf, Spring Security form login, and BCrypt
- MySQL with Spring Data JPA; Hibernate updates the schema on startup
- Banking flows: registration, deposit, withdrawal, transfer, and transaction history
- Ollama-backed assistant (TinyLlama by default)
- Actuator health and Prometheus endpoints
- Bootstrap 5 and Bootstrap Icons are loaded from jsDelivr at runtime

## Requirements

- JDK 21 (the Maven Wrapper downloads Maven 3.9.7)
- A reachable MySQL server and an existing `bankappdb` database
- Ollama is optional for application startup and banking features; it is required
  for AI chat. The configured default is `http://localhost:11434` with model
  `tinyllama`.

The upstream application had a default MySQL password (`Test@123`). JORVANTA
removes that fallback: `MYSQL_PASSWORD` must be supplied through the environment.
Do not commit `.env` or use development credentials in a deployed environment.

## Local setup

1. Create a local MySQL database. The included SQL helper contains
   `CREATE DATABASE bankappdb;`:

   ```bash
   mysql -u root -p < src/main/resources/static/mysql/SQLScript.txt
   ```

2. Copy `.env.example` to `.env`, set `MYSQL_PASSWORD` to the password for the
   selected MySQL user, and adjust the host/database values if needed.

3. Export the values for the current shell, then start the app:

   ```bash
   set -a
   . ./.env
   set +a
   ./mvnw spring-boot:run
   ```

4. Open [http://localhost:8080](http://localhost:8080). The app redirects to
   `/login`. Health is available at [http://localhost:8080/actuator/health](http://localhost:8080/actuator/health).

For AI chat, start Ollama separately, pull `tinyllama`, and keep `OLLAMA_URL`
pointing to the Ollama server. If it is unavailable, the rest of the banking
application remains usable.

## Test and package

The test suite includes the Spring application-context test, a JORVANTA
regression test for recipient balances after a transfer, and negative-deposit
validation. Tests use an isolated H2 MySQL-mode database configured under
`src/test/resources`.

```bash
./mvnw clean verify
```

Build the executable JAR with `./mvnw clean package`, or build the application
container with `docker build -t jorvanta .`. The Docker image still needs a
reachable MySQL service and the same database environment variables at runtime.

## Configuration and limitations

| Variable | Purpose | Default |
| --- | --- | --- |
| `MYSQL_HOST` | MySQL hostname | `localhost` |
| `MYSQL_PORT` | MySQL port | `3306` |
| `MYSQL_DATABASE` | Application database | `bankappdb` |
| `MYSQL_USER` | MySQL username | `root` |
| `MYSQL_PASSWORD` | MySQL password | Required |
| `OLLAMA_URL` | Ollama HTTP endpoint | `http://localhost:11434` |

`spring.jpa.hibernate.ddl-auto=update` and `useSSL=false` are retained from the
upstream local application configuration. Review these settings and use
versioned migrations and TLS before using any non-local deployment. Ollama's
model remains configured as `tinyllama` in `application.properties`.

## Upstream modifications

JORVANTA is a modified application derived from the `feat/gitops` branch at
commit `d37fe11f2e754fee6d5857cd19d183ba9fdf0c7d`. Modifications are limited to
project/app branding, server-side financial amount validation, pessimistic
account locking, refreshed account data, removal of the upstream default
database password, the JORVANTA responsive Thymeleaf interface, application-only
documentation, and app-specific ignore files. The original package structure,
Spring Boot dependency versions, entities, database tables and banking routes
are retained.
