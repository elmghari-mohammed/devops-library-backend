# CI — Responsabilités SonarQube & OWASP

## Mapping Fichiers ↔ Responsabilités

```
CI Pipeline (ci.groovy)
   │
   ├── SonarQube ←────────── sonar-project.properties
   │                              └── sources, projectKey, serveur
   │
   └── OWASP ←────────────── pom.xml <dependencies>
                                  └── chaque dépendance scannée
```

---

## SonarQube — Fichiers responsables

| Fichier | Responsabilité |
|---------|---------------|
| **`sonarqube/sonar-project.properties`** | Déclare les sources, tests, binaires, projectKey, serveur SonarQube |
| **`app/pom.xml`** | Identité Maven (groupId, artifactId) |
| **`app/src/main/java/`** | Code source analysé |
| **`app/src/test/java/`** | Tests analysés (coverage) |
| **`ci.groovy`** | Commande `./mvnw sonar:sonar` + Quality Gate |

### sonar-project.properties — ligne par ligne

```properties
sonar.projectKey=library-backend        # Identifiant unique dans SonarQube
sonar.projectName=Library Backend       # Nom affiché dans l'UI
sonar.host.url=http://sonarqube:9000    # Adresse du serveur SonarQube
sonar.java.binaries=target/classes      # Où sont les .class compilés
sonar.coverage.jacoco.xmlReportPaths=target/site/jacoco/jacoco.xml  # Rapport coverage
sonar.java.source=21                    # Version Java
sonar.sources=src/main/java             # DOSSIER du code source à analyser
sonar.tests=src/test/java               # DOSSIER des tests
sonar.language=java                     # Langage
```

### Comment SonarQube analyse-t-il ?

1. `./mvnw sonar:sonar` compile + analyse
2. SonarQube lit `sonar.sources=src/main/java` → parcourt tous les `.java`
3. Vérifie chaque fichier contre ses règles (bugs, vulnérabilités, code smells)
4. Envoie le rapport au serveur SonarQube
5. CI attend le verdict avec `waitForQualityGate`

---

## OWASP — Fichiers responsables

| Fichier | Responsabilité |
|---------|---------------|
| **`app/pom.xml`** (section `<dependencies>`) | Déclare toutes les dépendances à scanner |
| **`~/.dependency-check/`** | Cache local de la base NVD (téléchargée automatiquement) |
| **`target/dependency-check-report/`** | Rapport HTML généré après analyse |
| **`ci.groovy`** | Commande `./mvnw org.owasp:dependency-check-maven:check` |

### pom.xml — les dépendances responsables

```xml
<dependencies>
    <!-- Spring Boot WebMVC → scanne spring-boot-starter-webmvc:4.1.0 -->
    <dependency>
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-starter-webmvc</artifactId>
    </dependency>

    <!-- H2 Database → scanne h2:2.2.224 -->
    <dependency>
        <groupId>com.h2database</groupId>
        <artifactId>h2</artifactId>
        <scope>runtime</scope>
    </dependency>

    <!-- Spring Boot Test → scanne spring-boot-starter-test:4.1.0 -->
    <dependency>
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-starter-test</artifactId>
        <scope>test</scope>
    </dependency>

    <!-- ... 10 autres dépendances ... -->
</dependencies>
```

### Comment OWASP scanne-t-il ?

1. Lit `<dependencies>` dans `pom.xml`
2. Résout TOUT l'arbre des dépendances (directes + transitives)
3. Ex : `spring-boot-starter-webmvc` → télécharge aussi `spring-webmvc`, `jackson`, `tomcat`...
4. Pour CHAQUE JAR, cherche les CVE dans la base NVD
5. Si CVSS >= 7 → FAIL

---

## Résumé — Qui est responsable de quoi ?

```
┌─────────────────────────────────────────────────────┐
│                  pom.xml                              │
│  ┌─────────────────────────────┐  ┌────────────────┐ │
│  │ groupId, artifactId, version│  │ <dependencies>  │ │
│  │          ↓                  │  │      ↓          │ │
│  │     SonarQube lit           │  │  OWASP scanne   │ │
│  └─────────────────────────────┘  └────────────────┘ │
└─────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────┐
│              sonar-project.properties                 │
│  ┌─────────────────────────────────────────────────┐ │
│  │ sonar.sources → src/main/java  (DOSSIER code)   │ │
│  │ sonar.tests   → src/test/java  (DOSSIER tests)  │ │
│  │ sonar.host    → http://sonarqube:9000            │ │
│  └─────────────────────────────────────────────────┘ │
│               Responsable : SonarQule                │
└─────────────────────────────────────────────────────┘
```

| Outil | Fichier responsable | Ce qu'il définit |
|-------|--------------------|-----------------|
| SonarQube | `sonar-project.properties` | Quels dossiers analyser, projectKey, serveur |
| OWASP | `pom.xml <dependencies>` | Quelles bibliothèques scanner |
| Les deux | `pom.xml` (identité) | groupId:artifactId:version du projet |
| Les deux | `ci.groovy` | Quand et comment les lancer |
