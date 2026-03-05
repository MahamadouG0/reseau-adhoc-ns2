
BEGIN {
    print "Début de l'analyse..."
    sent = 0
    recv = 0
    drop = 0
    start_time = 0
    last_time = 0
    delay_sum = 0
    delay_count = 0
    
    # Fichiers de sortie
    print "# Temps Débit(kbps)" > "throughput.dat"
    print "# Temps Délai(ms)" > "delay.dat"
    print "# Temps Perte(%)" > "loss_rate.dat"
    
    # Variables pour le calcul du débit
    total_bytes = 0
    time_interval = 1.0  # intervalle de temps pour calcul du débit
    last_throughput_time = 0
}

/^s/ && /AGT/ && /cbr/ {
    # Événement d'envoi
    time = $2
    packet_id = $6
    packet_size = $8
    
    # Premier paquet
    if (sent == 0) start_time = time
    last_time = time
    
    # Enregistrer le temps d'envoi
    send_time[packet_id] = time
    packet_size_arr[packet_id] = packet_size
    sent++
    total_bytes += packet_size
    
    # Calcul du débit instantané
    if (time - last_throughput_time >= time_interval) {
        throughput = (total_bytes * 8) / (time_interval * 1000)  # kbps
        printf("%.2f %.2f\n", time, throughput) >> "throughput.dat"
        total_bytes = 0
        last_throughput_time = time
    }
}

/^r/ && /AGT/ && /cbr/ {
    # Événement de réception
    time = $2
    packet_id = $6
    
    # Calcul du délai
    if (send_time[packet_id] > 0) {
        delay = (time - send_time[packet_id]) * 1000  # ms
        printf("%.2f %.2f\n", time, delay) >> "delay.dat"
        delay_sum += delay
        delay_count++
    }
    recv++
}

/^d/ && /AGT/ && /cbr/ {
    # Événement de perte
    time = $2
    packet_id = $6
    
    drop++
    
    # Calcul du taux de perte cumulatif
    if (sent > 0) {
        loss_rate = (drop / sent) * 100
        printf("%.2f %.2f\n", time, loss_rate) >> "loss_rate.dat"
    }
}

END {
    # Calcul des statistiques finales
    duration = last_time - start_time
    if (duration <= 0) duration = 1
    
    # Vérifier si le fichier loss_rate.dat est vide et ajouter une ligne
    if (drop == 0) {
        # Si aucune perte, créer un fichier avec des valeurs nulles
        print "0 0" >> "loss_rate.dat"
        print "100 0" >> "loss_rate.dat"
    }
    
    # Calcul du débit moyen
    avg_pkt_size = 512
    avg_throughput = (recv * avg_pkt_size * 8) / (duration * 1000)
    
    # Taux de livraison
    delivery_rate = (sent > 0) ? (recv / sent) * 100 : 0
    loss_rate_total = (sent > 0) ? (drop / sent) * 100 : 0
    avg_delay = (delay_count > 0) ? delay_sum / delay_count : 0
    
    # Fichier de statistiques
    print "STATISTIQUES GLOBALES" > "stats.txt"
    print "====================" >> "stats.txt"
    printf("Durée analysée: %.2f s\n", duration) >> "stats.txt"
    printf("Paquets envoyés: %d\n", sent) >> "stats.txt"
    printf("Paquets reçus: %d\n", recv) >> "stats.txt"
    printf("Paquets perdus: %d\n", drop) >> "stats.txt"
    printf("Taux de livraison: %.2f%%\n", delivery_rate) >> "stats.txt"
    printf("Taux de perte: %.2f%%\n", loss_rate_total) >> "stats.txt"
    printf("Débit moyen: %.2f kbps\n", avg_throughput) >> "stats.txt"
    printf("Délai moyen: %.2f ms\n", avg_delay) >> "stats.txt"
    
    # Affichage console
    print "\n========================================"
    print "RÉSULTATS DE L'ANALYSE"
    print "========================================"
    printf("Paquets analysés: %d\n", sent)
    printf("Taux de livraison: %.2f%%\n", delivery_rate)
    printf("Débit moyen: %.2f kbps\n", avg_throughput)
    printf("Délai moyen: %.2f ms\n", avg_delay)
    print "========================================"
}
    
