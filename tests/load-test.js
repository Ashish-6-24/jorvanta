import http from 'k6/http';
import { check, sleep } from 'k6';

export const options = {
  stages: [
    { duration: '30s', target: 10 },
    { duration: '1m', target: 25 },
    { duration: '30s', target: 0 },
  ],
  thresholds: {
    http_req_failed: ['rate<0.005'],
    http_req_duration: ['p(95)<500'],
  },
};

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';

export default function () {
  for (const path of ['/login', '/register', '/api/test']) {
    const res = http.get(`${BASE_URL}${path}`);
    check(res, {
      'status is 200': (r) => r.status === 200,
    });
  }
  sleep(0.5);
}
