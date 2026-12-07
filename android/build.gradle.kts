allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
    // Android 端通过 sqflite 使用系统自带 SQLite；sqlite3_flutter_libs 仅用于
    // Windows / Linux / macOS 桌面端 FFI，打包 Android 时排除其原生 libsqlite3.so。
    configurations.configureEach {
        exclude(group = "eu.simonbinder", module = "sqlite3-native-library")
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
