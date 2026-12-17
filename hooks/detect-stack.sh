#!/usr/bin/env bash
# java-harness | SessionStart: phát hiện Java / Spring Boot / Maven và in STACK PROFILE vào context.
# Không có pom.xml → thoát im lặng (an toàn khi cài global).
set -o pipefail

ROOT="${CLAUDE_PROJECT_DIR:-$PWD}"
POM="$ROOT/pom.xml"
[ -f "$POM" ] || exit 0

ALL="$(find "$ROOT" -maxdepth 4 -name pom.xml -not -path '*/target/*' -not -path '*/node_modules/*' -exec cat {} + 2>/dev/null)"

tag() { printf '%s' "$2" | grep -oE "<$1>[^<]+</$1>" | head -1 | sed -E "s#</?$1>##g" | tr -d '[:space:]'; }
resolve() { # giải ${property} tối đa 5 cấp
  local v="$1" n=0 re='^\$\{([^}]+)\}$'
  while [[ "$v" =~ $re ]] && [ $n -lt 5 ]; do v="$(tag "${BASH_REMATCH[1]}" "$ALL")"; n=$((n+1)); done
  printf '%s' "$v"
}
vnum() { printf '%s' "$1" | awk -F. '{printf "%d", ($1+0)*1000 + ($2+0)}'; }
dep() { grep -q "<artifactId>$1</artifactId>" <<<"$ALL"; }  # here-string: tránh SIGPIPE + pipefail làm sai kết quả
has() { grep -qE -- "$1" <<<"$ALL"; }

# ---- Java target
JAVA=""
for t in maven.compiler.release java.version maven.compiler.target maven.compiler.source release; do
  v="$(resolve "$(tag "$t" "$ALL")")"; [ -n "$v" ] && { JAVA="$v"; break; }
done
JAVA="${JAVA#1.}"; JM="${JAVA%%.*}"; [[ "$JM" =~ ^[0-9]+$ ]] || JM=0

# ---- Spring Boot
BOOT=""
PARENT="$(sed -n '/<parent>/,/<\/parent>/p' "$POM")"
printf '%s' "$PARENT" | grep -q 'spring-boot-starter-parent' && BOOT="$(tag version "$PARENT")"
[ -z "$BOOT" ] && BOOT="$(printf '%s' "$ALL" | grep -A4 '<artifactId>spring-boot-dependencies</artifactId>' | grep -oE '<version>[^<]+' | head -1 | sed 's/<version>//')"
[ -z "$BOOT" ] && BOOT="$(tag spring-boot.version "$ALL")"
BOOT="$(resolve "$BOOT")"; BV="$(vnum "$BOOT")"

# ---- Maven / JDK runtime
MVN="mvn"; [ -f "$ROOT/mvnw" ] && MVN="./mvnw"
MAVEN=""
WRAP="$ROOT/.mvn/wrapper/maven-wrapper.properties"
[ -f "$WRAP" ] && MAVEN="$(grep -oE 'apache-maven-[0-9][0-9.]*[0-9]' "$WRAP" | head -1 | sed 's/apache-maven-//') (wrapper)"
[ -z "$MAVEN" ] && command -v mvn >/dev/null 2>&1 && MAVEN="$(mvn -v 2>/dev/null | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1) (system)"
JDK="$(java -version 2>&1 | head -1 | grep -oE '"[^"]+"' | tr -d '"')"
JDKM="${JDK#1.}"; JDKM="${JDKM%%[.+-]*}"; [[ "$JDKM" =~ ^[0-9]+$ ]] || JDKM=0
MODULES="$(grep -oE '<module>[^<]+' "$POM" | sed 's/<module>//' | paste -sd, - )"

# ---- Thư viện
F=()
dep spring-boot-starter-web && F+=(web); dep spring-boot-starter-webflux && F+=(webflux)
dep spring-boot-starter-data-jpa && F+=(jpa); dep spring-boot-starter-jdbc && F+=(jdbc); has 'mybatis' && F+=(mybatis)
dep spring-boot-starter-security && F+=(security); has 'oauth2-resource-server' && F+=(oauth2-resource-server)
dep spring-boot-starter-validation && F+=(validation); dep spring-boot-starter-actuator && F+=(actuator)
dep spring-boot-starter-data-redis && F+=(redis); dep spring-boot-starter-cache && F+=(cache); dep caffeine && F+=(caffeine)
dep spring-kafka && F+=(kafka); has '<artifactId>(spring-boot-starter-amqp|spring-rabbit)<' && F+=(rabbitmq)
dep spring-boot-starter-batch && F+=(batch); dep spring-boot-starter-mail && F+=(mail)
has 'flyway-core' && F+=(flyway); has '<artifactId>(liquibase-core|liquibase-maven-plugin)<' && F+=(liquibase)
dep lombok && F+=(lombok); has '<artifactId>mapstruct' && F+=(mapstruct)
has 'org.testcontainers' && F+=(testcontainers); has 'resilience4j' && F+=(resilience4j)
dep spring-boot-starter-websocket && F+=(websocket)
SRCS=(); for d in "$ROOT"/src/main "$ROOT"/*/src/main; do [ -d "$d" ] && SRCS+=("$d"); done   # root + module 1 cấp
[ ${#SRCS[@]} -gt 0 ] && grep -rqsE --include=*.java 'SseEmitter|ServerSentEvent' "${SRCS[@]}" && F+=(sse)
has 'shedlock' && F+=(shedlock); has 'springdoc-openapi' && F+=(springdoc); has 'querydsl' && F+=(querydsl)
dep postgresql && F+=(postgresql); has '<artifactId>(mysql-connector-j|mysql-connector-java)<' && F+=(mysql)
dep mariadb-java-client && F+=(mariadb); has '<artifactId>ojdbc' && F+=(oracle); dep mssql-jdbc && F+=(sqlserver)
FS=" ${F[*]} "; on() { [[ "$FS" == *" $1 "* ]]; }

VT=0
RES="$ROOT/src/main/resources"
if [ -d "$RES" ]; then
  grep -rqsE 'spring\.threads\.virtual\.enabled[[:space:]]*=[[:space:]]*true' "$RES" && VT=1
  grep -rhsA2 'virtual:' "$RES" 2>/dev/null | grep -qE 'enabled:[[:space:]]*true' && VT=1
fi

# ---- Directives
D=()
if [ "$JM" -gt 0 ]; then
  if   [ "$JM" -lt 11 ]; then D+=("Java $JM: KHÔNG var, record, text block, List.of, switch expression.")
  elif [ "$JM" -lt 17 ]; then D+=("Java $JM: được dùng var, List/Map.of; KHÔNG record, sealed, text block, pattern matching.")
  elif [ "$JM" -lt 21 ]; then D+=("Java $JM: dùng record (DTO/value object), switch expression, text block, pattern matching instanceof; KHÔNG virtual threads.")
  else D+=("Java $JM: được dùng record, sealed, pattern matching switch + record pattern, SequencedCollection, virtual threads."); fi
  [ "$JDKM" -gt 0 ] && [ "$JDKM" -lt "$JM" ] && D+=("CẢNH BÁO: JDK đang cài ($JDK) thấp hơn target ($JM) → build sẽ lỗi; báo người dùng đổi JDK, KHÔNG hạ target.")
else D+=("Không xác định được Java target → đọc maven-compiler-plugin/effective pom trước khi dùng cú pháp mới."); fi

if [ -n "$BOOT" ]; then
  if [ "$BV" -ge 3000 ]; then
    D+=("Spring Boot 3: namespace jakarta.* — CẤM javax.persistence/servlet/validation/annotation.")
    D+=("Security 6: lambda DSL, authorizeHttpRequests + requestMatchers; CẤM WebSecurityConfigurerAdapter, antMatchers, authorizeRequests.")
    D+=("Lỗi API dùng ProblemDetail; Hibernate 6; tracing Micrometer Tracing (không Sleuth); Redis prefix spring.data.redis.*.")
    [ "$BV" -ge 3002 ] && D+=("Boot >= 3.2: code mới dùng RestClient (không RestTemplate), JdbcClient cho JDBC thuần.")
  else
    D+=("Spring Boot 2: namespace javax.* — KHÔNG dùng jakarta.*; Redis prefix spring.redis.*.")
    [ "$BV" -ge 2007 ] && on security && D+=("Security: khai báo bean SecurityFilterChain, không kế thừa WebSecurityConfigurerAdapter.")
    [ "$BV" -lt 2007 ] && D+=("Boot < 2.7 đã hết hỗ trợ OSS: nêu rủi ro khi liên quan, KHÔNG tự nâng cấp.")
    D+=("Tránh API đã deprecated để dễ nâng cấp lên Boot 3.")
  fi
else D+=("Không thấy spring-boot-starter-parent/BOM ở root (có thể dùng parent nội bộ) → kiểm tra effective pom: $MVN -q help:effective-pom."); fi

[ "$VT" = 1 ] && D+=("Virtual threads ĐANG BẬT: không synchronized quanh I/O (Java < 24 → ReentrantLock); không pool VT; giới hạn DB/API ngoài bằng pool/Semaphore.")
on webflux && ! on web && D+=("Reactive (WebFlux): cấm blocking trên event loop; dùng WebClient/R2DBC; blocking bắt buộc → Schedulers.boundedElastic().")
on webflux && on web && D+=("Có cả web và webflux: runtime là MVC; WebClient chỉ là HTTP client, có timeout.")
on jpa && D+=("JPA: LAZY mọi association, open-in-view=false, chống N+1, projection cho truy vấn đọc.")
on mybatis && D+=("MyBatis: chỉ dùng #{}; CẤM \${} với dữ liệu đầu vào.")
on flyway && D+=("Schema qua Flyway (db/migration, V<n>__<mo_ta>.sql); KHÔNG sửa migration đã áp dụng.")
on liquibase && D+=("Schema qua Liquibase changelog; KHÔNG sửa changeset đã áp dụng.")
{ on jpa || on jdbc || on mybatis; } && ! on flyway && ! on liquibase && D+=("Không có công cụ migration: HỎI trước khi thay đổi schema.")
if on lombok; then D+=("Lombok có sẵn: cấm @Data/@EqualsAndHashCode/@ToString trên @Entity, cấm @SneakyThrows.")
elif [ "$JM" -ge 17 ]; then D+=("Không có Lombok: KHÔNG thêm; dùng record hoặc viết constructor/getter.")
else D+=("Không có Lombok: KHÔNG thêm; viết constructor/getter (Java $JM chưa có record)."); fi
on mapstruct && D+=("Mapping Entity <-> DTO dùng MapStruct.")
on testcontainers && D+=("Integration test dùng Testcontainers (DB thật), không H2.")
on redis && D+=("Redis: mọi key có TTL + namespace + version; cấm KEYS *.")
{ on kafka || on rabbitmq; } && D+=("Messaging: consumer idempotent, DLQ, Outbox cho event gắn với thay đổi DB.")
{ on redis || on cache || on caffeine || on kafka || on rabbitmq; } && D+=("Chạm cache/Redis/messaging → nạp skill cache-messaging-storage.")
{ on sse || on websocket; } && D+=("Có SSE/WebSocket: registry kết nối là cục bộ từng instance — chạm realtime → nạp skill realtime-sse-websocket.")
if on batch; then
  D+=("Spring Batch: job chạy lại phải an toàn (idempotent); nếu dùng restart thì JobParameters phải định danh lần chạy; giữ cách định danh JobInstance hiện có của repo; reader phân trang/cursor có fetchSize, commit theo chunk; skip/retry có giới hạn; state theo step đặt ở @StepScope/ExecutionContext, không ở field bean singleton.")
  if [ "$BV" -ge 3000 ]; then D+=("Spring Batch 5: JobBuilder/StepBuilder(name, jobRepository) + transactionManager; KHÔNG @EnableBatchProcessing (tắt auto-config Boot 3).")
  else D+=("Spring Batch 4: dùng JobBuilderFactory/StepBuilderFactory như code hiện có; không đổi spring.batch.jdbc.initialize-schema hay schema BATCH_* khi task không yêu cầu."); fi
fi
on mail && D+=("Mail: bắt buộc timeout SMTP (spring.mail.properties.mail.smtp.connectiontimeout/timeout/writetimeout); KHÔNG gửi trong DB transaction (sau commit/async/outbox); không log địa chỉ/nội dung mail; escape dữ liệu khi render template.")
on web && ! on security && D+=("Không có Spring Security: endpoint cần xác thực → HỎI cơ chế auth hiện có trước khi code.")
if on resilience4j; then D+=("Call ra ngoài bọc Resilience4j (TimeLimiter/CircuitBreaker/Retry/Bulkhead).")
else D+=("Chưa có Resilience4j: vẫn bắt buộc timeout cho mọi call ngoài; hỏi trước khi thêm thư viện."); fi
on postgresql && D+=("PostgreSQL: index bảng lớn bằng CREATE INDEX CONCURRENTLY (migration không transaction); hàng đợi dùng FOR UPDATE SKIP LOCKED.")
{ on mysql || on mariadb; } && D+=("MySQL/MariaDB InnoDB: REPEATABLE READ + gap lock dễ deadlock — điều kiện UPDATE/DELETE phải dùng index; DDL online ALGORITHM=INPLACE, LOCK=NONE.")
on oracle && D+=("Oracle: IN-list <= 1000 phần tử; ID dùng sequence.")
on shedlock && D+=("Job @Scheduled dùng @SchedulerLock (ShedLock).")
D+=("Build: $MVN -B -q ... ; dependency do Boot BOM quản lý KHÔNG khai báo <version>.")
[ -d "$ROOT/.claude/skills" ] && D+=("Skill .claude/skills/ không tự load: nạp theo bảng CLAUDE.md mục 3.")

echo "=== STACK PROFILE (java-harness, auto-detected) ==="
echo "Java target: ${JAVA:-?} | JDK runtime: ${JDK:-?}"
echo "Spring Boot: ${BOOT:-?} | Maven: ${MAVEN:-?} | Build cmd: $MVN"
[ -n "$MODULES" ] && echo "Modules: $MODULES"
echo "Libraries: ${F[*]:-(none detected)}"
echo "Directives:"
for d in "${D[@]}"; do echo "- $d"; done
echo "=== END STACK PROFILE ==="
exit 0
