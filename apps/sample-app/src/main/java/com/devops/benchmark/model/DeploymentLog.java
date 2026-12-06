package com.devops.benchmark.model;

import jakarta.persistence.*;
import java.time.LocalDateTime;

@Entity
@Table(name = "deployment_logs")
public class DeploymentLog {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false)
    private String version;

    @Column(nullable = false)
    private String deploymentMode;

    @Column(nullable = false)
    private String hostname;

    @Column(nullable = false)
    private LocalDateTime recordedAt;

    public DeploymentLog() {
    }

    public DeploymentLog(String version, String deploymentMode, String hostname, LocalDateTime recordedAt) {
        this.version = version;
        this.deploymentMode = deploymentMode;
        this.hostname = hostname;
        this.recordedAt = recordedAt;
    }

    public Long getId() {
        return id;
    }

    public String getVersion() {
        return version;
    }

    public String getDeploymentMode() {
        return deploymentMode;
    }

    public String getHostname() {
        return hostname;
    }

    public LocalDateTime getRecordedAt() {
        return recordedAt;
    }
}
