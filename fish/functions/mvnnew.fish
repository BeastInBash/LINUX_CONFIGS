function mvnnew --description 'Interactively create a Maven quickstart project'
    if not command -q mvn
        echo "mvn not found. Install it with: sudo pacman -S maven"
        return 1
    end

    # --- Project name (artifactId) ---
    set -l name
    while true
        read -P "Project name (e.g. chai-order-cli): " name
        or return 1
        if string match -qr '^[a-z][a-z0-9-]*$' -- $name
            break
        end
        echo "  Use lowercase letters, digits and dashes, starting with a letter."
    end

    if test -e $name
        echo "  ./$name already exists. Aborting."
        return 1
    end

    # --- Group ID ---
    set -l group
    while true
        read -P "Group ID: " -c com.saif group
        or return 1
        if string match -qr '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$' -- $group
            break
        end
        echo "  Use a dotted lowercase name like com.saif"
    end

    # --- Package (default: group + name without dashes) ---
    set -l default_pkg $group.(string replace -a -- - '' $name)
    set -l pkg
    while true
        read -P "Package: " -c $default_pkg pkg
        or return 1
        if string match -qr '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*$' -- $pkg
            break
        end
        echo "  Use a dotted lowercase name, no dashes (e.g. com.saif.chaiorder)"
    end

    # --- Java version ---
    set -l jv
    while true
        read -P "Java version: " -c 17 jv
        or return 1
        if string match -qr '^[0-9]+$' -- $jv; and test $jv -ge 8
            break
        end
        echo "  Enter a number like 17 or 21"
    end

    # --- Git ---
    read -P "Initialize git repo? [y/N]: " -l use_git
    or return 1

    echo
    echo "  name:    $name"
    echo "  groupId: $group"
    echo "  package: $pkg"
    echo "  java:    $jv"
    read -P "Create project? [Y/n]: " -l ok
    or return 1
    if string match -qir '^n' -- $ok
        echo "Cancelled."
        return 1
    end

    echo "Generating project..."
    mvn -B -q archetype:generate \
        -DarchetypeGroupId=org.apache.maven.archetypes \
        -DarchetypeArtifactId=maven-archetype-quickstart \
        -DarchetypeVersion=1.5 \
        -DgroupId=$group \
        -DartifactId=$name \
        -Dpackage=$pkg \
        -Dversion=1.0-SNAPSHOT \
        -DjavaCompilerVersion=$jv \
        -DinteractiveMode=false
    or begin
        echo "Maven failed to generate the project."
        return 1
    end

    # Make sure the Java version and .mvn folder are set even if the archetype changes
    sed -i "s|<maven.compiler.release>[0-9]*</maven.compiler.release>|<maven.compiler.release>$jv</maven.compiler.release>|" $name/pom.xml
    mkdir -p $name/.mvn
    touch $name/.mvn/jvm.config $name/.mvn/maven.config

    if string match -qir '^y' -- $use_git
        printf 'target/\n*.class\n.idea/\n*.iml\n.vscode/\n' >$name/.gitignore
        git -C $name init -q
        and echo "Initialized git repo."
    end

    set -l pkg_path (string replace -a . / $pkg)
    echo
    echo "Created ./$name"
    echo "  src/main/java/$pkg_path/App.java"
    echo "  src/test/java/$pkg_path/AppTest.java"
    echo
    echo "Next:"
    echo "  cd $name"
    echo "  mvn compile && java -cp target/classes $pkg.App"
end
