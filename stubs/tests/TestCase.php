<?php

namespace Tests;

use Illuminate\Foundation\Testing\TestCase as BaseTestCase;
use Illuminate\Foundation\Testing\WithCachedCommands;
use Illuminate\Foundation\Testing\WithCachedConfig;
use Illuminate\Foundation\Testing\WithCachedConnections;
use Illuminate\Foundation\Testing\WithCachedEvents;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Process;
use Illuminate\Support\Facades\Validator;
use Illuminate\Support\Sleep;

abstract class TestCase extends BaseTestCase
{
    use WithCachedCommands;
    use WithCachedConfig;
    use WithCachedConnections;
    use WithCachedEvents;

    protected function setUp(): void
    {
        parent::setUp();

        Http::preventStrayRequests();
        // Without fake([]) the prevention is silently ignored
        Process::fake([])->preventStrayProcesses();
        Sleep::preventStraySleeping();
        Validator::fakeDnsLookups();

        // Laravel sleeps on failed logins to hide timing: the guard above would fail those tests
        config(['auth.timebox_duration' => 0]);

        $this->withoutVite();
    }
}
