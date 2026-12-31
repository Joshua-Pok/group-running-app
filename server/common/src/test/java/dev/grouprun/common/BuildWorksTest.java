package dev.grouprun.common;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;

/** Proves the test setup runs. Delete it once this module has a real test. */
class BuildWorksTest {

    @Test
    void runsOnJava21() {
        assertThat(Runtime.version().feature()).isEqualTo(21);
    }
}
