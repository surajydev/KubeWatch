# === Stage 1: Build ===
FROM eclipse-temurin:21-jdk-alpine AS builder
WORKDIR /build

# Copy the build definition first so the dependency layer is cached between code changes
COPY pom.xml .
COPY .mvn .mvn
COPY mvnw .
# Retry once: right after Docker/Minikube starts, DNS inside build containers can briefly fail.
RUN chmod +x mvnw && (./mvnw dependency:go-offline -B -q || (sleep 10 && ./mvnw dependency:go-offline -B -q))

COPY src ./src
RUN ./mvnw package -DskipTests -B -q

# === Stage 2: Runtime ===
FROM eclipse-temurin:21-jre-alpine
WORKDIR /app

# Version label shown by the app and the dashboard; scripts/rolling-update.bat builds 1.0.1 to demo a rollout
ARG APP_VERSION=1.0.0
ENV APP_VERSION=${APP_VERSION}
LABEL org.opencontainers.image.title="kubewatch-app" \
      org.opencontainers.image.version="${APP_VERSION}"

# The JVM reads JAVA_TOOL_OPTIONS automatically (unlike JAVA_OPTS, which needs a shell wrapper).
# Size the heap from the container memory limit instead of the host's RAM.
# 60% leaves room under the 512Mi limit for metaspace, threads and buffers (non-heap memory).
ENV JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=60.0 -XX:+ExitOnOutOfMemoryError"

RUN addgroup -S appgroup && adduser -S appuser -G appgroup
COPY --from=builder /build/target/*.jar app.jar
RUN chown -R appuser:appgroup /app
USER appuser

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
  CMD wget -qO- http://localhost:8080/actuator/health/liveness || exit 1

ENTRYPOINT ["java", "-jar", "app.jar"]
