<?php

use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

pest()->extend(TestCase::class)
    // ->use(RefreshDatabase::class)
    ->in('Feature');

// Inside a git worktree's container there is no repository, and TIA would stop the run
if (is_dir(__DIR__.'/../.git')) {
    pest()->tia()->locally()->defaultBranch('main')->directory('storage/framework/testing/tia');
}
