---
name: nplus-test
description: |
  Write a test that ALSO catches N+1 queries, using hypersistence
  SQLStatementCountValidator + H2 in-memory + mock data. Works across any
  Spring Boot + JPA/Hibernate project (auto-detects the right library version).
  Trigger when: user asks to "write a unit test" / "viết unit test" for ANY
  layer — controller, service, or repository — in a Spring Boot/JPA project, or
  explicitly asks to test/detect N+1. N+1 coverage is mandatory on every such
  test request. Also run via /nplus-test.
---

Goal: EVERY test that reaches the DB (controller/service/repository through the
real persistence layer) asserts the SQL count, not just the data — so N+1 is
caught automatically. N+1 coverage is mandatory, not opt-in.

## Which layer is being tested?

- **Repository** — test it directly against H2 (skeleton below).
- **Service** — if the service calls repositories that load associations, test it
  through the REAL repository layer on H2 (not Mockito-mocked repos), then assert
  the query count around the service call. A fully-mocked service test cannot
  detect N+1 — if you write one, ALSO add an integration-style test on the real
  query path.
- **Controller** — a MockMvc test with a mocked service cannot detect N+1. Cover
  the endpoint's persistence path with a `@SpringBootTest` (or a service/repo
  slice) that runs the real query and asserts the count.
- The counting mechanism (datasource-proxy wrapper + reset/assert) is identical
  at every layer; only the entry point you call changes.

## Step 1 — Detect version, pick the library artifact

Maven: `./mvnw -q help:evaluate -Dexpression=hibernate.version -DforceStdout`
(or read the `spring-boot-starter-parent` version). Gradle: check the Spring
Boot plugin version. Map to the matching hypersistence artifact:

| Spring Boot | Hibernate | artifactId | jakarta? |
|-------------|-----------|------------|----------|
| 3.2 / 3.3+  | 6.4–6.6   | `hypersistence-utils-hibernate-63` | yes |
| 3.1         | 6.2       | `hypersistence-utils-hibernate-62` | yes |
| 3.0         | 6.1       | `hypersistence-utils-hibernate-60` | yes |
| 2.7         | 5.6       | `hypersistence-utils-hibernate-55` | no (`javax.persistence`) |
| 2.6 / 2.5   | 5.4/5.6   | `hypersistence-utils-hibernate-55` | no |

Confirm the exact artifact/version resolves before writing code:
`./mvnw -q dependency:get -Dartifact=io.hypersistence:<artifactId>:<version>`
(3.7.x is a safe recent line; -55 tops out at 3.7.0).

## Step 2 — Add test-scope deps if missing (build file)

- `io.hypersistence:<artifactId>:<version>` — scope `test`
- `net.ttddyy:datasource-proxy:1.10` — scope `test`  ⚠️ REQUIRED: it's `provided`
  upstream (not transitive); the validator counts via its `QueryCountHolder`.
- `com.h2database:h2` — scope `test` (version managed by the Spring Boot parent)

## Step 3 — H2 profile (create if missing, don't overwrite an existing one)

New file `src/test/resources/application-h2test.yml` — a SEPARATE profile so you
never break existing Postgres/Testcontainer tests on the `test` profile:

```yaml
spring:
  datasource:
    url: jdbc:h2:mem:testdb;DB_CLOSE_DELAY=-1;DB_CLOSE_ON_EXIT=FALSE
    driver-class-name: org.h2.Driver
    username: sa
    password: ""
  jpa:
    hibernate:
      ddl-auto: create-drop
    properties:
      hibernate:
        dialect: org.hibernate.dialect.H2Dialect   # Hibernate 6 auto-detects; keep for H5
        generate_statistics: true
    show-sql: true
```

## Step 4 — Write the test (isolated slice)

Prefer reusing the real entity. But if it drags in exotic Postgres-only column
types (jsonb, arrays, custom dialect) that won't DDL on H2, use a small
self-contained parent/child entity pair in the test's own package instead, and
scope scanning to it — so `create-drop` builds only those tables.

Skeleton (Hibernate 5 / `javax`; swap to `jakarta.persistence` on Hibernate 6):

```java
@DataJpaTest
@ActiveProfiles("h2test")
@AutoConfigureTestDatabase(replace = AutoConfigureTestDatabase.Replace.NONE) // use the yml H2 datasource
@ContextConfiguration(classes = MyTest.TestJpaConfig.class)                  // isolate entity/repo scan
class MyTest {
    @Autowired TestEntityManager em;
    @Autowired AuthorRepository repo;

    @BeforeEach void seed() {
        // ...persist mock parent+child rows...
        em.flush();   // force SQL
        em.clear();   // drop L1 cache so reads really hit the DB
        SQLStatementCountValidator.reset();
    }

    @Test void optimized_isSingleSelect() {
        var rows = repo.findAllWithChildren();      // JOIN FETCH / @EntityGraph
        rows.forEach(r -> r.getChildren().size());
        SQLStatementCountValidator.assertSelectCount(1);   // ideal count
    }

    @Test void naive_triggersNPlusOne() {           // proves the guard actually fires
        var rows = repo.findAll();
        rows.forEach(r -> r.getChildren().size());  // 1 + N selects
        assertThatThrownBy(() -> SQLStatementCountValidator.assertSelectCount(1))
            .isInstanceOf(SQLStatementCountMismatchException.class);
    }

    @SpringBootConfiguration
    @EnableAutoConfiguration
    @EntityScan(basePackageClasses = MyTest.class)
    @EnableJpaRepositories(considerNestedRepositories = true, basePackageClasses = MyTest.class)
    static class TestJpaConfig {
        @Bean static BeanPostProcessor dsCountingProxy() {   // wrap DataSource so queries are counted
            return new BeanPostProcessor() {
                @Override public Object postProcessAfterInitialization(Object b, String n) {
                    return (b instanceof DataSource && !(b instanceof ProxyDataSource))
                        ? ProxyDataSourceBuilder.create((DataSource) b).name("nplus-ds").countQuery().build()
                        : b;
                }
            };
        }
    }
}
```

Validator class: `io.hypersistence.utils.jdbc.validator.SQLStatementCountValidator`
(+ `SQLStatementCountMismatchException`).

## Step 5 — Run in isolation & report

`./mvnw -o test -Dtest=MyTest`. If unrelated broken tests block module compile,
run only your file (see the project's testing rule). Report select counts.

## Gotchas (why the obvious way fails)

- `SQLStatementCountValidator` is NOT a Hibernate `StatementInspector` — do NOT
  set it as `hibernate.session_factory.statement_inspector` (context won't start).
  It counts via datasource-proxy, hence the DataSource wrapper above.
- Counting needs the datasource-proxy `.countQuery()` wrapper — without it,
  counts stay 0 and asserts pass silently.
- Keep a separate `h2test` profile; overwriting `test` breaks Postgres/Testcontainer suites.
- JPQL uses the entity NAME (`@Entity(name=...)`), not the Java class name.
- Skip N+1 entirely for pure-logic tests with no DB/association — say so in one line.
