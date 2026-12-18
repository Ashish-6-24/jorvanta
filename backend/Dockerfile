# syntax=docker/dockerfile:1

ARG TEMURIN_JDK_TAG=21-jdk-alpine
ARG TEMURIN_JDK_DIGEST=sha256:c07bb82e004a166b5d3d63b84ad70e2e822f228505e2e0c0b8dfdc2890d22f13
ARG TEMURIN_JRE_TAG=21-jre-alpine
ARG TEMURIN_JRE_DIGEST=sha256:5d7689f47d670aca766b9503a70bccc2d73b4eb9221ae8f714ae958313c4ce70

FROM eclipse-temurin:${TEMURIN_JDK_TAG}@${TEMURIN_JDK_DIGEST} AS build
FROM eclipse-temurin:${TEMURIN_JRE_TAG}@${TEMURIN_JRE_DIGEST} AS runtime

FROM build AS compile
WORKDIR /app
COPY pom.xml mvnw ./
COPY .mvn ./.mvn
RUN chmod +x mvnw
RUN --mount=type=cache,target=/root/.m2 ./mvnw dependency:go-offline -B
COPY src ./src
RUN --mount=type=cache,target=/root/.m2 ./mvnw clean package -DskipTests -B

FROM runtime
ENV OTEL_SERVICE_NAME=jorvanta OTEL_RESOURCE_ATTRIBUTES=deployment.environment=dev,service.version=1.0.0 OTEL_TRACES_EXPORTER=otlp OTEL_METRICS_EXPORTER=none OTEL_LOGS_EXPORTER=none OTEL_EXPORTER_OTLP_PROTOCOL=http/protobuf
WORKDIR /app
RUN set -eu && apk upgrade --no-cache && addgroup -g 10001 -S devsecops && adduser -u 10001 -S -G devsecops devsecops && apk add --no-cache --virtual .dl 'curl>=8.23.0-r0' && curl -fsSL --proto '=https' --proto-redir '=https' --tlsv1.2 -o /app/opentelemetry-javaagent.jar "https://github.com/open-telemetry/opentelemetry-java-instrumentation/releases/download/v2.34.0/opentelemetry-javaagent.jar" && apk del .dl && printf "%s  %s\n" "da44154cea128257779c8a782b9651fd7c0c6aa177cd3810f9a867ac8509555d" "/app/opentelemetry-javaagent.jar" > /tmp/otel.sha256 && sha256sum -c /tmp/otel.sha256 && rm -f /tmp/otel.sha256 && chmod 0644 /app/opentelemetry-javaagent.jar
COPY --link --from=compile /app/target/*.jar app.jar
USER 10001:10001
EXPOSE 8080
ENTRYPOINT ["java", "-javaagent:/app/opentelemetry-javaagent.jar", "-jar", "app.jar"]
