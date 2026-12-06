package com.devops.benchmark;

import com.devops.benchmark.model.DeploymentLog;
import com.devops.benchmark.repository.DeploymentLogRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.CommandLineRunner;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.context.annotation.Bean;

import java.net.InetAddress;
import java.time.LocalDateTime;

@SpringBootApplication
public class BenchmarkApplication {

    private static final Logger log = LoggerFactory.getLogger(BenchmarkApplication.class);

    public static void main(String[] args) {
        SpringApplication.run(BenchmarkApplication.class, args);
    }

    @Bean
    CommandLineRunner initDatabase(DeploymentLogRepository repository,
                                  @Value("${app.version:1.0.0}") String version,
                                  @Value("${app.deployment-mode:unknown}") String mode) {
        return args -> {
            String host = "unknown";
            try {
                host = InetAddress.getLocalHost().getHostName();
            } catch (Exception ignored) {
            }

            try {
                DeploymentLog deploymentLog = new DeploymentLog(version, mode, host, LocalDateTime.now());
                repository.save(deploymentLog);
                log.info("Recorded deployment log in PostgreSQL: version={}, mode={}, host={}", version, mode, host);
            } catch (Exception e) {
                log.warn("Database connection not ready yet or unavailable: {}", e.getMessage());
            }
        };
    }
}
