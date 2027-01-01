<?php

arch('sleeps go through the Sleep helper')
    ->expect(['sleep', 'usleep', 'time_nanosleep', 'time_sleep_until'])
    ->not->toBeUsed();
