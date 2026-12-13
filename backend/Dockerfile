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
WORKDIR /app
RUN apk update && apk upgrade --no-cache \
 && addgroup -g 10001 -S devsecops \
 && adduser -u 10001 -S -G devsecops devsecops
COPY --link --from=compile /app/target/*.jar app.jar
USER 10001:10001
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]
