// Supabase Config
const SUPABASE_URL = 'https://drohskjgaakvfbiippib.supabase.co';
const SUPABASE_KEY = 'sb_publishable_IxzJX-sWXQintEWVbdN1Rg_CftjiT4b';

const supabase = supabase.createClient(SUPABASE_URL, SUPABASE_KEY);

// DOM Elements
const connectionDot = document.getElementById('connection-dot');
const connectionText = document.getElementById('connection-text');
const waterLevelBar = document.getElementById('water-level-bar');
const waterLevelText = document.getElementById('water-level-text');
const waterStatusText = document.getElementById('water-status-text');
const motorDisplay = document.getElementById('motor-status-display');
const motorStatusText = document.getElementById('motor-status-text');
const motorToggle = document.getElementById('motor-toggle');
const voltageText = document.getElementById('voltage-text');
const currentText = document.getElementById('current-text');
const powerText = document.getElementById('power-text');
const billText = document.getElementById('bill-text');
const alertsList = document.getElementById('alerts-list');

// Initial Fetch
async function fetchLatestData() {
    try {
        const { data: sensorData, error: sensorError } = await supabase
            .from('sensor_data')
            .select('*')
            .order('created_at', { ascending: false })
            .limit(1);

        if (sensorData && sensorData.length > 0) {
            updateDashboard(sensorData[0]);
            setConnectionStatus(true);
        }

        const { data: alertsData } = await supabase
            .from('alerts')
            .select('*')
            .order('created_at', { ascending: false })
            .limit(5);
            
        updateAlerts(alertsData);

        const { data: billData } = await supabase
            .from('energy_bills')
            .select('*')
            .order('month', { ascending: false })
            .limit(1);
        
        if (billData && billData.length > 0) {
            billText.innerText = billData[0].cost_inr.toFixed(2);
        }

    } catch (e) {
        console.error(e);
        setConnectionStatus(false);
    }
}

// Update UI
function updateDashboard(data) {
    // Water Level
    const level = data.water_level_pct || 0;
    waterLevelText.innerText = level;
    
    // Circle math (circumference = 440)
    const offset = 440 - (440 * level) / 100;
    waterLevelBar.style.strokeDashoffset = offset;

    if (level < 20) {
        waterLevelBar.style.stroke = '#ef4444'; // red
        waterStatusText.innerText = 'Critically Low';
    } else if (level > 90) {
        waterLevelBar.style.stroke = '#22c55e'; // green
        waterStatusText.innerText = 'Tank Full';
    } else {
        waterLevelBar.style.stroke = '#3b82f6'; // blue
        waterStatusText.innerText = 'Normal Level';
    }

    // Motor
    const isMotorOn = data.motor_state === 'ON';
    if (isMotorOn) {
        motorDisplay.classList.add('on');
        motorStatusText.innerText = 'ON';
        motorToggle.checked = true;
    } else {
        motorDisplay.classList.remove('on');
        motorStatusText.innerText = 'OFF';
        motorToggle.checked = false;
    }

    // Metrics
    voltageText.innerText = data.voltage || 0;
    currentText.innerText = data.current_amps || 0;
    powerText.innerText = data.power_w || 0;
}

function updateAlerts(alerts) {
    if (!alerts || alerts.length === 0) {
        alertsList.innerHTML = '<li>No recent alerts</li>';
        return;
    }

    alertsList.innerHTML = '';
    alerts.forEach(alert => {
        const li = document.createElement('li');
        const time = new Date(alert.created_at).toLocaleTimeString([], {hour: '2-digit', minute:'2-digit'});
        li.innerHTML = `<span>${alert.message}</span> <span>${time}</span>`;
        if (alert.type === 'WARNING') li.classList.add('warning');
        if (alert.type === 'FAULT') li.classList.add('fault');
        alertsList.appendChild(li);
    });
}

function setConnectionStatus(isConnected) {
    if (isConnected) {
        connectionDot.classList.add('connected');
        connectionText.innerText = 'Live';
    } else {
        connectionDot.classList.remove('connected');
        connectionText.innerText = 'Offline';
    }
}

// Listen for Realtime Changes
supabase
  .channel('public:sensor_data')
  .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'sensor_data' }, payload => {
    updateDashboard(payload.new);
    setConnectionStatus(true);
  })
  .subscribe();

supabase
  .channel('public:alerts')
  .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'alerts' }, payload => {
      // Just refresh alerts on new alert
      fetchLatestData(); 
  })
  .subscribe();

// Motor Control Toggle
motorToggle.addEventListener('change', async (e) => {
    const action = e.target.checked ? 'MOTOR_ON' : 'MOTOR_OFF';
    
    // Insert command to Supabase
    const { error } = await supabase
        .from('commands')
        .insert([{ action: action, mode: 'MANUAL' }]);
        
    if (error) {
        console.error('Error sending command:', error);
        alert('Failed to send command');
        e.target.checked = !e.target.checked; // Revert
    }
});

// Init
fetchLatestData();
