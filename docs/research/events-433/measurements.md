# Measurements — issue #433

Captured by Andvari (worker-5), 22 December 2026, on w129-15. No user IDs or credentials are included. `q4matrix-en` is exploratory evidence: its unexpected results led to the explicit refusal assertions in the final matrix. The first timing pass for mode 3 posting is superseded by the two final filtered runs. The earlier table-50151 pilot is excluded entirely.

```json
{
  "q4final": [
    {
      "language": "en-US",
      "r": {
        "language": "en-US",
        "ok": true,
        "mode": "local",
        "exitCode": 0,
        "durationMs": 8869,
        "passed": 15,
        "failed": 0,
        "skipped": 0,
        "errors": 0
      }
    },
    {
      "language": "is-IS",
      "r": {
        "language": "is-IS",
        "ok": true,
        "mode": "local",
        "exitCode": 0,
        "durationMs": 10596,
        "passed": 15,
        "failed": 0,
        "skipped": 0,
        "errors": 0
      }
    }
  ],
  "q4matrix-en": {
    "language": "en-US",
    "ok": false,
    "mode": "local",
    "exitCode": 2,
    "durationMs": 7615,
    "passed": 7,
    "failed": 3,
    "skipped": 0,
    "errors": 0,
    "failures": [
      {
        "name": "C_IndirectPlain",
        "message": "You are not allowed to schedule background tasks. Ask your system administrator to give you permission to do so. Specifically, you need Insert, Modify and Delete Permissions for the Error Message Register table.",
        "classname": "50155 X433 Permission Tests ori"
      },
      {
        "name": "D_IndirectProperty",
        "message": "You are not allowed to schedule background tasks. Ask your system administrator to give you permission to do so. Specifically, you need Insert, Modify and Delete Permissions for the Error Message Register table.",
        "classname": "50155 X433 Permission Tests ori"
      },
      {
        "name": "E_DirectPlain",
        "message": "Sorry, the current permissions prevented the action. (TableData 2000000175 Scheduled Task Read: Base Application)",
        "classname": "50155 X433 Permission Tests ori"
      }
    ]
  },
  "second-cache": {
    "entity": "requests",
    "method": "POST",
    "statusCode": 201,
    "durationMs": 53,
    "created": {
      "command": "cache",
      "mode": 0,
      "result": "before:callbacks=0;setup=1;matches=0;old= table=100433 incoming=No/No/No/No;;after:callbacks=0;setup=1;matches=0;old= table=100433 incoming=No/No/No/No;",
      "sameUser": false
    }
  },
  "second-old": {
    "entity": "requests",
    "method": "POST",
    "statusCode": 201,
    "durationMs": 50,
    "created": {
      "command": "old",
      "mode": 0,
      "result": "callbacks=4;setup=1;matches=2;old=10, table=100433 incoming=No/No/No/No;",
      "sameUser": false
    }
  },
  "q4final-and-probes": [
    {
      "language": "en-US",
      "r": {
        "language": "en-US",
        "ok": true,
        "mode": "local",
        "exitCode": 0,
        "durationMs": 8869,
        "passed": 15,
        "failed": 0,
        "skipped": 0,
        "errors": 0
      }
    },
    {
      "language": "is-IS",
      "r": {
        "language": "is-IS",
        "ok": true,
        "mode": "local",
        "exitCode": 0,
        "durationMs": 10596,
        "passed": 15,
        "failed": 0,
        "skipped": 0,
        "errors": 0
      }
    },
    {
      "body": {
        "command": "config",
        "mode": 2
      },
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 136,
        "created": {
          "command": "config",
          "mode": 2,
          "result": "mode=2",
          "sameUser": false
        }
      }
    },
    {
      "body": {
        "command": "old"
      },
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 53,
        "created": {
          "command": "old",
          "mode": 0,
          "result": "callbacks=4;setup=1;matches=2;old=10,20, table=100433 incoming=No/No/No/No;",
          "sameUser": false
        }
      }
    },
    {
      "body": {
        "command": "rollback"
      },
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 101,
        "created": {
          "command": "rollback",
          "mode": 0,
          "result": "rollback:entryAbsent=true;taskAbsent=Yes",
          "sameUser": false
        }
      }
    },
    {
      "body": {
        "command": "enqueue",
        "mode": 1
      },
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 64,
        "created": {
          "command": "enqueue",
          "mode": 1,
          "result": "queued",
          "sameUser": false
        }
      }
    },
    {
      "body": {
        "command": "send"
      },
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 6160,
        "created": {
          "command": "send",
          "mode": 0,
          "result": "before=3;after=3;selectionSizes=1,2,1,;shipmentElectronicBefore=Yes;shipmentElectronicClearedAfter=Yes;postAndSendCompleted=true",
          "sameUser": false
        }
      }
    }
  ],
  "timings-final1": [
    {
      "mode": 0,
      "command": "config",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 70,
        "created": {
          "command": "config",
          "mode": 0,
          "result": "mode=0",
          "sameUser": false
        }
      }
    },
    {
      "mode": 0,
      "command": "bulk",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 1084,
        "created": {
          "command": "bulk",
          "mode": 0,
          "result": "ms=378 milliseconds;callbacks=0;setup=0;matches=0;old=",
          "sameUser": false
        }
      }
    },
    {
      "mode": 0,
      "command": "post",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 63816,
        "created": {
          "command": "post",
          "mode": 0,
          "result": "ms=22 seconds 755 milliseconds;callbacks=3000;setup=0;matches=0;old=",
          "sameUser": false
        }
      }
    },
    {
      "mode": 1,
      "command": "config",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 38,
        "created": {
          "command": "config",
          "mode": 1,
          "result": "mode=1",
          "sameUser": false
        }
      }
    },
    {
      "mode": 1,
      "command": "bulk",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 867,
        "created": {
          "command": "bulk",
          "mode": 1,
          "result": "ms=24 milliseconds;callbacks=0;setup=0;matches=0;old=",
          "sameUser": false
        }
      }
    },
    {
      "mode": 1,
      "command": "post",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 54720,
        "created": {
          "command": "post",
          "mode": 1,
          "result": "ms=19 seconds 479 milliseconds;callbacks=3000;setup=0;matches=0;old=",
          "sameUser": false
        }
      }
    },
    {
      "mode": 2,
      "command": "config",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 53,
        "created": {
          "command": "config",
          "mode": 2,
          "result": "mode=2",
          "sameUser": false
        }
      }
    },
    {
      "mode": 2,
      "command": "bulk",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 19036,
        "created": {
          "command": "bulk",
          "mode": 2,
          "result": "ms=4 seconds 21 milliseconds;callbacks=5000;setup=0;matches=5000;old=0,0,0,",
          "sameUser": false
        }
      }
    },
    {
      "mode": 2,
      "command": "post",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 74938,
        "created": {
          "command": "post",
          "mode": 2,
          "result": "ms=31 seconds 865 milliseconds;callbacks=3000;setup=0;matches=2000;old=",
          "sameUser": false
        }
      }
    },
    {
      "mode": 3,
      "command": "config",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 46,
        "created": {
          "command": "config",
          "mode": 3,
          "result": "mode=3",
          "sameUser": false
        }
      }
    },
    {
      "mode": 3,
      "command": "bulk",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 15579,
        "created": {
          "command": "bulk",
          "mode": 3,
          "result": "ms=11 seconds 100 milliseconds;callbacks=5000;setup=0;matches=0;old=0,0,0,",
          "sameUser": false
        }
      }
    },
    {
      "mode": 3,
      "command": "post",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 57760,
        "created": {
          "command": "post",
          "mode": 3,
          "result": "ms=19 seconds 182 milliseconds;callbacks=3000;setup=0;matches=0;old=",
          "sameUser": false
        }
      }
    }
  ],
  "timings-final2": [
    {
      "mode": 0,
      "command": "config",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 237,
        "created": {
          "command": "config",
          "mode": 0,
          "origin": "Api",
          "result": "mode=0",
          "sameUser": false
        }
      }
    },
    {
      "mode": 0,
      "command": "bulk",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 539,
        "created": {
          "command": "bulk",
          "mode": 0,
          "origin": "Api",
          "result": "ms=21 milliseconds;callbacks=0;setup=0;matches=0;old=",
          "sameUser": false
        }
      }
    },
    {
      "mode": 0,
      "command": "post",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 59322,
        "created": {
          "command": "post",
          "mode": 0,
          "origin": "Api",
          "result": "ms=23 seconds 816 milliseconds;callbacks=3000;setup=0;matches=0;old=",
          "sameUser": false
        }
      }
    },
    {
      "mode": 1,
      "command": "config",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 55,
        "created": {
          "command": "config",
          "mode": 1,
          "origin": "Api",
          "result": "mode=1",
          "sameUser": false
        }
      }
    },
    {
      "mode": 1,
      "command": "bulk",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 389,
        "created": {
          "command": "bulk",
          "mode": 1,
          "origin": "Api",
          "result": "ms=27 milliseconds;callbacks=0;setup=0;matches=0;old=",
          "sameUser": false
        }
      }
    },
    {
      "mode": 1,
      "command": "post",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 46545,
        "created": {
          "command": "post",
          "mode": 1,
          "origin": "Api",
          "result": "ms=16 seconds 515 milliseconds;callbacks=3000;setup=0;matches=0;old=",
          "sameUser": false
        }
      }
    },
    {
      "mode": 2,
      "command": "config",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 66,
        "created": {
          "command": "config",
          "mode": 2,
          "origin": "Api",
          "result": "mode=2",
          "sameUser": false
        }
      }
    },
    {
      "mode": 2,
      "command": "bulk",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 5049,
        "created": {
          "command": "bulk",
          "mode": 2,
          "origin": "Api",
          "result": "ms=2 seconds 16 milliseconds;callbacks=5000;setup=0;matches=5000;old=0,0,0,",
          "sameUser": false
        }
      }
    },
    {
      "mode": 2,
      "command": "post",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 35808,
        "created": {
          "command": "post",
          "mode": 2,
          "origin": "Api",
          "result": "ms=14 seconds 957 milliseconds;callbacks=3000;setup=0;matches=2000;old=",
          "sameUser": false
        }
      }
    },
    {
      "mode": 3,
      "command": "config",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 53,
        "created": {
          "command": "config",
          "mode": 3,
          "origin": "Api",
          "result": "mode=3",
          "sameUser": false
        }
      }
    },
    {
      "mode": 3,
      "command": "bulk",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 6221,
        "created": {
          "command": "bulk",
          "mode": 3,
          "origin": "Api",
          "result": "ms=3 seconds 469 milliseconds;callbacks=5000;setup=0;matches=0;old=0,0,0,",
          "sameUser": false
        }
      }
    },
    {
      "mode": 3,
      "command": "post",
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 39604,
        "created": {
          "command": "post",
          "mode": 3,
          "origin": "Api",
          "result": "ms=16 seconds 290 milliseconds;callbacks=3000;setup=0;matches=0;old=",
          "sameUser": false
        }
      }
    }
  ],
  "timings-filter-repeat": {
    "entity": "requests",
    "method": "POST",
    "statusCode": 201,
    "durationMs": 54242,
    "created": {
      "command": "post",
      "mode": 3,
      "origin": "Api",
      "result": "ms=19 seconds 380 milliseconds;callbacks=3000;setup=0;matches=0;old=",
      "sameUser": false
    }
  },
  "interfaces-before": [
    {
      "mode": 50200,
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 263,
        "created": {
          "command": "interfaces",
          "mode": 50200,
          "result": "{\"table\":100433,\"sync\":true,\"definitions\":[\"synthetic\"],\"data\":{\"called\":true},\"sample\":true,\"hasSetup\":false,\"summary\":\"\",\"match\":true,\"settings\":{},\"methodsCalled\":12}",
          "sameUser": false
        }
      }
    },
    {
      "mode": 50201,
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 56,
        "created": {
          "command": "interfaces",
          "mode": 50201,
          "result": "{\"table\":100433,\"sync\":true,\"definitions\":[\"synthetic\"],\"data\":{\"called\":true},\"sample\":true,\"hasSetup\":true,\"summary\":\"synthetic summary\",\"match\":false,\"settings\":{\"called\":true},\"methodsCalled\":12}",
          "sameUser": false
        }
      }
    }
  ],
  "interfaces-after": [
    {
      "mode": 50200,
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 92,
        "created": {
          "command": "interfaces",
          "mode": 50200,
          "result": "{\"table\":0,\"sync\":false,\"definitions\":[],\"data\":{},\"sample\":false,\"hasSetup\":false,\"summary\":\"\",\"match\":true,\"settings\":{},\"methodsCalled\":12}",
          "sameUser": false
        }
      }
    },
    {
      "mode": 50201,
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 27,
        "created": {
          "command": "interfaces",
          "mode": 50201,
          "result": "{\"table\":0,\"sync\":false,\"definitions\":[],\"data\":{},\"sample\":false,\"hasSetup\":false,\"summary\":\"\",\"match\":true,\"settings\":{},\"methodsCalled\":12}",
          "sameUser": false
        }
      }
    },
    {
      "mode": 0,
      "r": {
        "entity": "requests",
        "method": "POST",
        "statusCode": 201,
        "durationMs": 24,
        "created": {
          "command": "interfaces",
          "mode": 0,
          "result": "{\"table\":0,\"sync\":false,\"definitions\":[],\"data\":{},\"sample\":false,\"hasSetup\":false,\"summary\":\"\",\"match\":true,\"settings\":{},\"methodsCalled\":12}",
          "sameUser": false
        }
      }
    }
  ],
  "backgroundCache": {
    "entity": "requests",
    "method": "GET",
    "statusCode": 200,
    "durationMs": 23,
    "rowCount": 1,
    "hasMore": false,
    "rows": [
      {
        "command": "enqueue",
        "result": "background-cache:before:callbacks=0;setup=1;matches=0;old= table=100433 incoming=No/No/No/No;;after:callbacks=0;setup=1;matches=0;old= table=100433 incoming=No/No/No/No;",
        "sameUser": true
      }
    ]
  },
  "event-execution-final": {
    "entity": "requests",
    "method": "GET",
    "statusCode": 200,
    "durationMs": 33,
    "rowCount": 3,
    "hasMore": false,
    "rows": [
      {
        "command": "enqueue",
        "origin": "",
        "result": "background-cache:before:callbacks=0;setup=1;matches=0;old= table=100433 incoming=No/No/No/No;;after:callbacks=0;setup=1;matches=0;old= table=100433 incoming=No/No/No/No;",
        "sameUser": true
      },
      {
        "command": "enqueue",
        "origin": "Api",
        "result": "executed;clientType=Background",
        "sameUser": true
      },
      {
        "command": "enqueue",
        "origin": "Web",
        "result": "executed;clientType=Background",
        "sameUser": true
      }
    ]
  },
  "ui-api-execution": {
    "entity": "requests",
    "method": "GET",
    "statusCode": 200,
    "durationMs": 51,
    "rowCount": 2,
    "hasMore": false,
    "rows": [
      {
        "command": "enqueue",
        "result": "executed;clientType=Background",
        "sameUser": true
      },
      {
        "command": "enqueue",
        "result": "executed;clientType=Background",
        "sameUser": true
      }
    ]
  },
  "send-records-final": {
    "entity": "requests",
    "method": "POST",
    "statusCode": 201,
    "durationMs": 2973,
    "created": {
      "command": "send",
      "mode": 0,
      "origin": "Api",
      "result": "before=3;after=3;selectionSizes=1,2,1,;shipmentElectronicBefore=Yes;shipmentElectronicClearedAfter=Yes;postAndSendCompleted=true",
      "sameUser": false
    }
  }
}
```
