package com.devops.benchmark.controller;

import com.devops.benchmark.model.DeploymentLog;
import com.devops.benchmark.repository.DeploymentLogRepository;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.net.InetAddress;
import java.time.LocalDateTime;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

@RestController
public class BenchmarkController {

    private final DeploymentLogRepository repository;

    @Value("${app.version:1.0.0}")
    private String appVersion;

    @Value("${app.deployment-mode:unknown}")
    private String deploymentMode;

    @Value("${app.environment:lab}")
    private String environment;

    public BenchmarkController(DeploymentLogRepository repository) {
        this.repository = repository;
    }

    private String resolveHostname() {
        try {
            return InetAddress.getLocalHost().getHostName();
        } catch (Exception e) {
            return "unknown-host";
        }
    }

    @GetMapping("/")
    public ResponseEntity<Map<String, Object>> rootInfo() {
        Map<String, Object> response = new HashMap<>();
        response.put("service", "DevOps Benchmark Application (Java 21, Spring Boot 3, JPA, PostgreSQL)");
        response.put("version", appVersion);
        response.put("deploymentMode", deploymentMode);
        response.put("environment", environment);
        response.put("hostname", resolveHostname());
        response.put("timestamp", LocalDateTime.now().toString());
        return ResponseEntity.ok(response);
    }

    @GetMapping({"/version", "/api/version"})
    public ResponseEntity<Map<String, String>> version() {
        Map<String, String> response = new HashMap<>();
        response.put("version", appVersion);
        response.put("mode", deploymentMode);
        response.put("hostname", resolveHostname());
        return ResponseEntity.ok(response);
    }

    @GetMapping("/api/healthz")
    public ResponseEntity<Map<String, String>> healthz() {
        Map<String, String> response = new HashMap<>();
        response.put("status", "UP");
        response.put("version", appVersion);
        return ResponseEntity.ok(response);
    }

    @GetMapping("/api/logs")
    public ResponseEntity<List<DeploymentLog>> getRecentLogs() {
        return ResponseEntity.ok(repository.findTop10ByOrderByRecordedAtDesc());
    }
}
