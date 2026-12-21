import asyncio
import contextlib
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from aiohttp import web

spec = importlib.util.spec_from_file_location("codex_limits", Path(__file__).parents[1] / "codex-limits.py")
limits = importlib.util.module_from_spec(spec)
spec.loader.exec_module(limits)


def snapshot(used=40):
    return {"rateLimits": {"primary": {
        "usedPercent": used, "windowDurationMins": 300, "resetsAt": 1800000000,
    }, "secondary": {
        "usedPercent": 20, "windowDurationMins": 10080, "resetsAt": 1800500000,
    }}}


class SocketLifecycleTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.environment = patch.dict(os.environ, {"CODEX_HOME": self.directory.name})
        self.environment.start()
        self.addCleanup(self.environment.stop)
        self.retry = patch.object(limits, "RECONNECT_INTERVAL", 0.02)
        self.retry.start()
        self.addCleanup(self.retry.stop)
        limits.socket_path().parent.mkdir()
        self.runner = None
        self.connections = set()
        self.response = snapshot()
        self.error = False
        self.silent = False
        self.requests = 0
        self.outputs = asyncio.Queue()
        self.refresh = asyncio.Event()
        self.watcher = asyncio.create_task(limits.watch(self.outputs.put_nowait, self.refresh))

    async def asyncTearDown(self):
        self.watcher.cancel()
        with contextlib.suppress(asyncio.CancelledError):
            await self.watcher
        await self.stop_server()

    async def next_output(self):
        return await asyncio.wait_for(self.outputs.get(), 2)

    async def start_server(self):
        async def handler(request):
            socket = web.WebSocketResponse()
            await socket.prepare(request)
            self.connections.add(socket)
            try:
                async for message in socket:
                    data = json.loads(message.data)
                    if data.get("method") == "initialize":
                        await socket.send_json({"id": data["id"], "result": {}})
                    elif data.get("method") == "account/rateLimits/read":
                        self.requests += 1
                        if self.silent:
                            continue
                        reply = {"id": data["id"]}
                        if self.error:
                            reply["error"] = {"code": -1, "message": "PRIVATE_ACCOUNT_DETAILS"}
                        else:
                            reply["result"] = self.response
                        await socket.send_json(reply)
            finally:
                self.connections.discard(socket)
            return socket

        app = web.Application()
        app.router.add_get("/", handler)
        self.runner = web.AppRunner(app)
        await self.runner.setup()
        await web.UnixSite(self.runner, str(limits.socket_path())).start()

    async def stop_server(self):
        for socket in list(self.connections):
            await socket.close()
        if self.runner:
            await self.runner.cleanup()
            self.runner = None
        limits.socket_path().unlink(missing_ok=True)

    async def test_discovery_refresh_notifications_close_and_reconnect(self):
        self.assertFalse((await self.next_output())["ok"])
        await self.start_server()
        result = await self.next_output()
        self.assertEqual([(w["label"], w["remaining"]) for w in result["windows"]], [("5h", 60), ("7d", 80)])

        self.response = snapshot(55)
        self.refresh.set()
        self.assertEqual((await self.next_output())["windows"][0]["remaining"], 45)
        self.assertEqual(self.requests, 2)

        for socket in self.connections:
            await socket.send_json({"method": "account/rateLimits/updated", "params": snapshot(60)})
        self.assertEqual((await self.next_output())["windows"][0]["remaining"], 40)

        await self.stop_server()
        disconnected = await self.next_output()
        self.assertFalse(disconnected["ok"])
        self.assertNotIn("windows", disconnected)

        self.response = snapshot(70)
        await self.start_server()
        self.assertEqual((await self.next_output())["windows"][0]["remaining"], 30)

    async def test_backend_error_hides_values_and_manual_refresh_recovers(self):
        await self.next_output()
        await self.start_server()
        self.assertTrue((await self.next_output())["ok"])
        self.error = True
        self.refresh.set()
        result = await self.next_output()
        self.assertFalse(result["ok"])
        self.assertNotIn("PRIVATE_ACCOUNT_DETAILS", json.dumps(result))
        self.assertNotIn("windows", result)
        self.error = False
        self.refresh.set()
        self.assertTrue((await self.next_output())["ok"])

    async def test_request_timeout_hides_previous_values(self):
        await self.next_output()
        await self.start_server()
        self.assertTrue((await self.next_output())["ok"])
        self.silent = True
        with patch.object(limits, "REQUEST_TIMEOUT", 0.05):
            self.refresh.set()
            self.assertFalse((await self.next_output())["ok"])

    async def test_periodic_refresh(self):
        await self.next_output()
        with patch.object(limits, "REFRESH_INTERVAL", 0.05):
            await self.start_server()
            self.assertTrue((await self.next_output())["ok"])
            self.response = snapshot(50)
            self.assertEqual((await self.next_output())["windows"][0]["remaining"], 50)


if __name__ == "__main__":
    unittest.main()
