rootProject.name = "group-run-server"

dependencyResolutionManagement {
    repositoriesMode = RepositoriesMode.FAIL_ON_PROJECT_REPOS
    repositories { mavenCentral() }
}

include("common", "app-api", "live-gateway", "stream-jobs", "load-gen")
