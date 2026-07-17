# Stage 1 : Build
FROM eclipse-temurin:21-jdk-alpine AS builder
WORKDIR /app
COPY app/pom.xml app/mvnw ./
COPY app/.mvn .mvn
RUN ./mvnw dependency:go-offline
COPY app/src src
RUN ./mvnw clean package -DskipTests

# Stage 2 : Run (sécurisé)
FROM eclipse-temurin:21-jre-alpine
RUN addgroup -S app && adduser -S app -G app
USER app
WORKDIR /app
COPY --from=builder /app/target/*.jar app.jar
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]
