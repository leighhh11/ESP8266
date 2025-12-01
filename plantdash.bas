' 🌱 PLANT MONITORING MODULE (Merged with PLdash functions)
Sub Class_Globals
	Private Root As B4XView
	Private xui As XUI

	' 🌿 Plant info
	Private imgPlant As B4XView
	Private lblName As B4XView
	Private lblVariety As B4XView
	Private Panel As Panel
	Private btnBack As ImageView

	' 🌡 Sensor readings
	Private pdlblPh As Label
	Private pdlblHumid As Label
	Private pdlblTemp As Label
	Private lblMoist As Label
	Private mstsens As Button
	Private Home As Button
	Private btnweds As Button

	' 🔁 Scroll controls
	Private PanelScroll As Panel
	Private ScrollView1 As ScrollView

	' 🧭 Navigation pages
	Public Hp As home
	Public DB As dashboard

	' 🌐 Networking
	Private client As Socket
	Private inStream As TextReader
	Private outStream As TextWriter
	Private serverIP As String = "10.227.178.111"
	Private serverPort As Int = 80

	' ⚙️ Timer and control flags
	Private scanActive As Boolean = False
	Private isConnecting As Boolean = False
	Private tmr As Timer
	Private ImageView1 As ImageView

	Private lblDatePlanted As Label
	Private lblDateToBeHarvest As Label
	Private lblDays As Label
	Public SelectedPlantID As Int

	' 🪴 Soil moisture low alert control (from PLdash)
	Private lastMoistureStatus As Boolean = True ' true = safe, false = alerted
	Private lastPHStatus As String
	Private SoilMoistNotif As Label
	Private SoilPH As Label
	Private SoilHumid As Label
	Private SoilTem As Label
	Private SoilMoist As Label
	Private SoilPhValue As Label
	Private Humid As Label
	Private Tempt As Label
	Private LabelStatus As Label
	Private Back As ImageView
	Private btnChange As Button
	Private btnRemove As Button
	Private btnProfilePic As Button

	'********************************************************************
	'* REGISTER AT https://openweathermap.org/ TO GET YOUR FREE API KEY *
	'********************************************************************
	Private Weather_APIKey As String = "384ae704bfdbc87a3a8318794cca6b7c"

	Private Degrees, Speed As Double
	Private Temperature As Float
	Private ToastMsg As BCToast
	Private Sunrise, Sunset, WeatherIcon, WeatherCondition, Area As String

	Private BtnManualUpdate As B4XView
	Private B4XImgWeather As B4XImageView
	Private LblTemperature, LblCity, LblSunrise, LblSunset, LblWindspeed As B4XView

	Private PanCompass As B4XView
	Public B4XImgCompass, B4XImgArrow, B4XImgUp, B4XImgDown As B4XImageView
	Public APBLoading As AnotherProgressBar

	' Added for automatic updates
	Private WeatherTimer As Timer

	#If B4A
	Private Notify As Notification
#End If

	' =============================================
	' PLANT DASHBOARD MODULE
	' =============================================
	' Status and day labels
	Private lblFert As Label

	' Store planting time and water/fertilizer state
	Private PlantStart As Long
	Private LastWatered As Long
	Private LastFertilized As Long

	' Realtime update timer
	Private dayTimer As Timer

	' Plant data
	Private plantList As List
	Private currentPlantIndex As Int
End Sub

' 🔹 Initialize class
Public Sub Initialize As Object
	plantList.Initialize
	currentPlantIndex = 0
	Return Me
End Sub

' 🔹 Page creation
Private Sub B4XPage_Created (Root1 As B4XView)
	Root = Root1
	Root.LoadLayout("plantdash")

	' Add page if using B4XPages
	B4XPages.AddPage("home", Hp)

	' Initialize network or other stuff
	Try
		client.Initialize("client")
		client.Connect(serverIP, serverPort, 5000)
	Catch
		Log("Socket Initialized/Connect Failed: " & LastException)
	End Try

	tmr.Initialize("tmr", 500)
	SetupScroll

	' Load saved plants
	LoadPlantList

	LabelStatus.Color = Colors.Blue
	LabelStatus.TextColor = Colors.White
	LabelStatus.Text = "Checking plant status..."
	LabelStatus.Gravity = Gravity.CENTER
	LabelStatus.Enabled = True

	lblFert.Color = Colors.RGB(0, 150, 0)
	lblFert.TextColor = Colors.White
	lblFert.Gravity = Gravity.CENTER
	lblFert.Text = "Fertilizer status..."
	lblFert.Enabled = True

	' If no plant exists, add a default one
	If plantList.Size = 0 Then AddNewPlant("Plant 1")

	' Day timer (updates every minute)
	dayTimer.Initialize("dayTimer", 60000)
	dayTimer.Enabled = True

	' Show current plant
	ShowCurrentPlant

	'init UI placeholders (guard against Null)
	Try
		If pdlblPh.IsInitialized Then pdlblPh.Text = "PH: --"
		If pdlblHumid.IsInitialized Then pdlblHumid.Text = "Humidity: --"
		If pdlblTemp.IsInitialized Then pdlblTemp.Text = "Temperature: --"
		If lblMoist.IsInitialized Then lblMoist.Text = "Soil Moisture: --"
		If LabelStatus.IsInitialized Then LabelStatus.Text = "🌱 Sweet corn planted!"
	Catch
		Log("UI init error: " & LastException)
	End Try

	B4XPages.SetTitle(Me, "Plant Dashboard")

	ToastMsg.Initialize(Root)
	ToastMsg.pnl.Color = xui.Color_White

	SetImages

	'==================================
	' Start automatic weather updates
	'==================================
	WeatherTimer.Initialize("WeatherTimer", 60 * 60 * 1000) '1 hour
	WeatherTimer.Enabled = True

#If B4A
	Notify.Initialize
	Notify.Icon = "icon"
	Notify.Sound = True
#End If

	' Run first weather attempt after a short delay so other pages can initialize
	CallSubDelayed(Me, "AutoStartWeather")
End Sub

' -------------------------
' Images loader (safe)
' -------------------------
Sub SetImages
	Try
		B4XImgCompass.Bitmap = xui.LoadBitmap(File.DirAssets, "compass.png")
		B4XImgArrow.Bitmap = xui.LoadBitmap(File.DirAssets, "direction.png")
		B4XImgUp.Bitmap = xui.LoadBitmap(File.DirAssets, "up.png")
		B4XImgDown.Bitmap = xui.LoadBitmap(File.DirAssets, "down.png")
	Catch
		Log("SetImages error: " & LastException)
	End Try
End Sub


' -------------------------
' Get current plant safely
' -------------------------
Private Sub GetCurrentPlant As Map
	If plantList.IsInitialized = False Or plantList.Size = 0 Then Return Null
	If currentPlantIndex < 0 Or currentPlantIndex >= plantList.Size Then currentPlantIndex = 0
	Return plantList.Get(currentPlantIndex)
End Sub

' -------------------------
' Show current plant safely
' -------------------------
Private Sub ShowCurrentPlant
	Dim plant As Map = GetCurrentPlant
	If plant = Null Then
		ToastMessageShow("No plant available.", False)
		LabelStatus.Text = "No plant selected"
		lblDays.Text = "Day 0"
		lblFert.Text = "No fertilizer info"
		Return
	End If
	UpdatePlantStatus(plant, 30, 45, 32)
End Sub

Private Sub SafeGetLong(plant As Map, key As String, defaultValue As Long) As Long
	Dim value As Object = plant.GetDefault(key, defaultValue)
	If value = Null Then Return defaultValue
	Return value
End Sub

' ---------------------------------------------
' UPDATE PLANT STATUS
' ---------------------------------------------
Private Sub UpdatePlantStatus(plant As Map, Moisture As Int, Humidity As Int, Temp As Int)
	Dim PlantStart As Long = SafeGetLong(plant, "PlantStart", DateTime.Now)
	Dim LastWatered As Long = SafeGetLong(plant, "LastWatered", DateTime.Now)
	Dim LastFertilized As Long = SafeGetLong(plant, "LastFertilized", DateTime.Now)

	Dim daysPassed As Int = Max(1, (DateTime.Now - PlantStart) / DateTime.TicksPerDay)
	lblDays.Text = "Day " & daysPassed & " - " & plant.GetDefault("Name", "Unknown Plant")

	' Water check
	Dim daysSinceWater As Int = (DateTime.Now - LastWatered) / DateTime.TicksPerDay
	If daysSinceWater >= 7 Or Moisture < 40 Then
		LabelStatus.Text = "Needs Water 💧" & CRLF & "(Tap to confirm watering)"
	Else
		LabelStatus.Text = "Water OK ✔️"
	End If

	' Fertilizer check
	Dim daysSinceFert As Int = (DateTime.Now - LastFertilized) / DateTime.TicksPerDay
	Dim fertMsg As String
	If daysSinceFert < 14 Then
		fertMsg = "Too early for fertilizer 🌱"
	Else If daysSinceFert < 28 Then
		fertMsg = "Apply fertilizer 🌱 (Tap to confirm)"
	Else
		fertMsg = "Fertilizer overdue ⚠️ (Tap to confirm)"
	End If
	lblFert.Text = fertMsg
End Sub

Public Sub AddNewPlantFromDashboard(plant As Map)
	If plantList.IsInitialized = False Then plantList.Initialize
	plantList.Add(plant)
	SavePlantList
	ShowCurrentPlant
End Sub

' -------------------------
' Water confirmation
' -------------------------
Private Sub LabelStatus_Click
	If LabelStatus.Text.Contains("Needs Water") = False Then
		xui.MsgboxAsync("No watering needed right now.", "Info")
		InsertLog("WaterConfirm_Click → No watering needed for plant: " & GetCurrentPlant.Get("Name"))
		Return
	End If

	Dim plant As Map = GetCurrentPlant
	If plant = Null Then
		InsertLog("WaterConfirm_Click → ERROR: plant = Null")
		Return
	End If

	Dim sf As Object = xui.Msgbox2Async("Did you water the plant?", "Confirm Watering", "Yes", "Cancel", "", Null)
	Wait For (sf) Msgbox_Result (Result As Int)

	If Result = xui.DialogResponse_Positive Then
		plant.Put("LastWatered", DateTime.Now)
		SavePlantList
		UpdatePlantStatus(plant, 60, 45, 32)
		ToastMessageShow("✅ Watering confirmed.", False)
		InsertLog("WaterConfirm_Click → User CONFIRMED watering for plant: " & plant.Get("Name") & " at " & DateTime.Date(DateTime.Now))
	Else
		ToastMessageShow("❌ Watering cancelled.", False)
		InsertLog("WaterConfirm_Click → User CANCELLED watering for plant: " & plant.Get("Name"))
	End If
End Sub

' -------------------------
' Fertilizer confirmation
' -------------------------
Private Sub lblFert_Click
	Dim plant As Map = GetCurrentPlant
	If plant = Null Then
		InsertLog("FertilizerConfirm_Click → ERROR: plant = Null")
		Return
	End If

	If lblFert.Text.Contains("Apply") = False And lblFert.Text.Contains("overdue") = False Then
		xui.MsgboxAsync("No fertilizer needed right now.", "Info")
		InsertLog("FertilizerConfirm_Click → Fertilizer NOT needed for plant: " & plant.Get("Name"))
		Return
	End If

	Dim sf As Object = xui.Msgbox2Async("Did you apply fertilizer?", "Confirm Fertilizer", "Yes", "Cancel", "", Null)
	Wait For (sf) Msgbox_Result (Result As Int)

	If Result = xui.DialogResponse_Positive Then
		plant.Put("LastFertilized", DateTime.Now)
		SavePlantList
		UpdatePlantStatus(plant, 30, 45, 32)
		ToastMessageShow("✅ Fertilizer confirmed.", False)
		InsertLog("FertilizerConfirm_Click → User CONFIRMED fertilizer for plant: " & plant.Get("Name") & " at " & DateTime.Date(DateTime.Now))
	Else
		ToastMessageShow("❌ Action cancelled.", False)
		InsertLog("FertilizerConfirm_Click → User CANCELLED fertilizer for plant: " & plant.Get("Name"))
	End If
End Sub


' -------------------------
' Timer tick
' -------------------------
Private Sub dayTimer_Tick
	ShowCurrentPlant
End Sub

' -------------------------
' Save/load plants
' -------------------------
Private Sub SavePlantList
	Try
		Dim saveList As List
		saveList.Initialize
		Dim json As JSONGenerator
		For Each plant As Map In plantList
			json.Initialize(plant)
			saveList.Add(json.ToString)
		Next
		File.WriteList(File.DirInternal, "plants.dat", saveList)
	Catch
		Log("Error saving plant list")
	End Try
End Sub


Private Sub LoadPlantList
	plantList.Initialize
	Try
		If File.Exists(File.DirInternal, "plants.dat") Then
			Dim saveList As List = File.ReadList(File.DirInternal, "plants.dat")
			For Each s As String In saveList
				Dim parser As JSONParser
				parser.Initialize(s)
				Dim plant As Map = parser.NextObject
				plantList.Add(plant)
			Next
		End If
	Catch
		Log("Error loading plant list")
	End Try
End Sub



' -------------------------
' Add new plant (starts at Day 1)
' -------------------------
Public Sub AddNewPlant(Name As String)
	Dim plant As Map
	plant.Initialize
	plant.Put("Name", Name)
	plant.Put("PlantStart", DateTime.Now)
	plant.Put("LastWatered", DateTime.Now - (Rnd(7, 16) * DateTime.TicksPerDay))
	plant.Put("LastFertilized", DateTime.Now - (Rnd(14, 29) * DateTime.TicksPerDay))

	plantList.Add(plant)
	currentPlantIndex = plantList.Size - 1
	SavePlantList
	ShowCurrentPlant
	ToastMessageShow("✅ New plant added!", False)
End Sub


' -------------------------
' Reset current plant schedule
' -------------------------
Public Sub ResetDayTimer
	Dim plant As Map = GetCurrentPlant
	If plant = Null Then Return

	plant.Put("PlantStart", DateTime.Now)
	plant.Put("LastWatered", DateTime.Now - (Rnd(7, 16) * DateTime.TicksPerDay))
	plant.Put("LastFertilized", DateTime.Now - (Rnd(14, 29) * DateTime.TicksPerDay))

	SavePlantList
	ShowCurrentPlant
	ToastMessageShow("✅ Plant schedule reset!", False)
End Sub

' -------------------------
' Switch plants
' -------------------------
Public Sub NextPlant
	If plantList.Size = 0 Then Return
	currentPlantIndex = (currentPlantIndex + 1) Mod plantList.Size
	ShowCurrentPlant
End Sub

Public Sub PreviousPlant
	If plantList.Size = 0 Then Return
	currentPlantIndex = (currentPlantIndex - 1 + plantList.Size) Mod plantList.Size
	ShowCurrentPlant
End Sub

'========================================
' LOCATION / WEATHER START
'========================================
Sub AutoStartWeather
	' If location is available -> FetchWeather
	' Otherwise request GPS / location and fetch when available.
	Try
#If B4A
		If Main.Location.LastLocation = Null Then
			Log("AutoStartWeather: LastLocation is null -> starting GPS")
			Main.Location.StartGps
			Return
		End If
#Else If B4i
		' B4i code path: start location manager
		Main.Location.LocationManager.Start(0)
		Return
#Else If B4J
		' For desktop: fetch IP-based location as fallback
		Main.Location.FetchJSON("https://api.myip.com", True)
		Return
#End If
	Catch
		Log("AutoStartWeather error: " & LastException)
	End Try

	' If we reach here and location exists, call FetchWeather
	CallSubDelayed(Me, "FetchWeather")
End Sub

Private Sub WeatherTimer_Tick
	' Animate arrow reset; then try to obtain location again and fetch
	If B4XImgArrow <> Null Then
		Try
			B4XImgArrow.mBase.SetRotationAnimated(500, 0)
		Catch
		End Try
	End If

#If B4A
	Main.Location.StartGps
#Else If B4i
	Main.Location.LocationManager.Start(0)
#Else If B4J
	Main.Location.FetchJSON("https://api.myip.com", True)
#End If
End Sub

Sub FetchWeather
	' Check location availability before requesting
	Try
#If B4A
		If Main.Location.LastLocation = Null Then
			Log("FetchWeather: No location available - skipping fetch.")
			Return
		End If
		Dim lat As Double = Main.Location.LastLocation.Latitude
		Dim lon As Double = Main.Location.LastLocation.Longitude
#Else If B4i
		' B4i path: add appropriate checks
        If Main.Location.LocationManager.LastLocation = Null Then
            Log("FetchWeather: No location (B4i) - skipping")
            Return
        End If
        Dim lat As Double = Main.Location.LocationManager.LastLocation.Latitude
        Dim lon As Double = Main.Location.LocationManager.LastLocation.Longitude
#Else If B4J
		' B4J fallback - user implemented IP lookup should set needed values.
        If Main.Location.LastLocation = Null Then
            Log("FetchWeather: No location (B4J) - skipping")
            Return
        End If
        Dim lat As Double = Main.Location.LastLocation.Latitude
        Dim lon As Double = Main.Location.LastLocation.Longitude
#End If

		Dim url As String = $"http://api.openweathermap.org/data/2.5/weather?lat=${lat}&lon=${lon}&appid=${Weather_APIKey}"$
		Dim Job As HttpJob
		Job.Initialize("", Me)
		Job.Download(url)
		Log("FetchWeather -> " & url)

		Wait For (Job) JobDone(Job As HttpJob)

		If Job.Success Then
#If B4A
			If File.Exists(File.DirInternal, "WeatherForecast.txt") Then File.Delete(File.DirInternal, "WeatherForecast.txt")
			File.WriteString(File.DirInternal, "WeatherForecast.txt", Job.GetString)
#Else If B4i or B4J
			If File.Exists(File.DirTemp, "WeatherForecast.txt") Then File.Delete(File.DirTemp, "WeatherForecast.txt")
			File.WriteString(File.DirTemp, "WeatherForecast.txt", Job.GetString)
#End If
			ParseWeather

			' Update UI safely (guard Nulls)
			Try
				If LblTemperature <> Null Then LblTemperature.Text = $"${NumberFormat(Temperature - 273.15, 1, 0)}°C with ${WeatherCondition}"$
				If LblWindspeed <> Null Then LblWindspeed.Text = $"Wind speed ${NumberFormat(Speed / 1.609, 1, 0)} MPH at ${NumberFormat(Degrees, 0, 0)}°"$
				If LblSunrise <> Null Then LblSunrise.Text = "Sun rises at " & Sunrise
				If LblSunset <> Null Then LblSunset.Text = "Sun sets at " & Sunset
				If LblCity <> Null Then LblCity.Text = $"${Area} area"$
				If B4XImgArrow <> Null Then B4XImgArrow.mBase.SetRotationAnimated(500, Degrees)
			Catch
				Log("FetchWeather -> UI update error: " & LastException)
			End Try

#If B4A
			Notify.SetInfo($"Weather Update: ${Area}"$, $"${NumberFormat(Temperature - 273.15, 1, 0)}°C, ${WeatherCondition}"$, Main)
			Notify.Notify(1)
#End If
		Else
			Log($"FetchWeather Error: ${Job.ErrorMessage}"$)
		End If
		Job.Release
	Catch
		Log("FetchWeather exception: " & LastException)
	End Try
End Sub

Sub ParseWeather
	Try
		Dim Parser As JSONParser
#If B4A
		Parser.Initialize(File.ReadString(File.DirInternal, "WeatherForecast.txt"))
#Else If B4i or B4J
        Parser.Initialize(File.ReadString(File.DirTemp, "WeatherForecast.txt"))
#End If

		Dim JSONRoot As Map = Parser.NextObject
		If JSONRoot = Null Then
			Log("ParseWeather: JSONRoot is Null")
			Return
		End If

		Dim weather As List = JSONRoot.Get("weather")
		If weather <> Null Then
			For Each colweather As Map In weather
				WeatherIcon = colweather.Get("icon")
				Try
					If B4XImgWeather <> Null And WeatherIcon <> Null Then B4XImgWeather.Bitmap = xui.LoadBitmap(File.DirAssets, $"${WeatherIcon}.png"$)
				Catch
				End Try
				WeatherCondition = colweather.Get("description")
				Exit
			Next
		End If

		Dim MainM As Map = JSONRoot.Get("main")
		If MainM <> Null Then Temperature = MainM.Get("temp")

		Dim sys As Map = JSONRoot.Get("sys")
		If sys <> Null Then
			Sunrise = UnixTimeToTicks(sys.Get("sunrise"))
			Sunset = UnixTimeToTicks(sys.Get("sunset"))
		End If

		Dim wind As Map = JSONRoot.Get("wind")
		If wind <> Null Then
			If wind.ContainsKey("deg") Then Degrees = wind.Get("deg")
			If wind.ContainsKey("speed") Then Speed = wind.Get("speed")
		End If

		If JSONRoot.ContainsKey("name") Then Area = JSONRoot.Get("name")

		ToastMsg.Show($"Weather updated for ${Area}"$)
	Catch
		Log("ParseWeather error: " & LastException)
	End Try
End Sub

Sub UnixTimeToTicks(UnixTime As Long) As String
	Try
		If UnixTime = 0 Then Return ""
		Dim TargetTime As Long = UnixTime * DateTime.TicksPerSecond
		DateTime.TimeFormat = "HH:mm"
		DateTime.SetTimeZone(DateTime.TimeZoneOffset)
		Return DateTime.Time(TargetTime)
	Catch
		Return ""
	End Try
End Sub




'Sub B4XPage_Appear
	'Log("🌱 Loading Plant ID: " & SelectedPlantID)
	'Dim plantID As Int = SelectedPlantID


'Dim Job As HttpJob
	'Job.Initialize("LoadMonitoring", Me)
	'Job.Download("http://" & Globals.ServerIP & "/SoilMate_php_connection/PlantMonitoring.php?id=" & plantID)
	'Wait For (Job) JobDone(Job As HttpJob)

	'If Job.Success Then
		'Log("✅ Raw Response: " & Job.GetString)
		'Dim parser As JSONParser
		'parser.Initialize(Job.GetString)
		'Dim data As Map = parser.NextObject

		'Dim datePlantedStr As String = data.GetDefault("date_planted", "")
		'Dim dateToHarvestStr As String = data.GetDefault("date_to_harvest", "")
		'Dim daysToHarvest As String = data.GetDefault("days_to_harvest", "0")

		'If datePlantedStr = "" Or datePlantedStr.ToLowerCase = "null" Then
			'lblDatePlanted.Text = "N/A"
		'Else
			'lblDatePlanted.Text = datePlantedStr
		'End If

		'If dateToHarvestStr = "" Or dateToHarvestStr.ToLowerCase = "null" Then
			'lblDateToBeHarvest.Text = "N/A"
		'Else
			'lblDateToBeHarvest.Text = dateToHarvestStr
		'End If

		'Dim daysPlanted As Int = 0
		'If datePlantedStr <> "" And datePlantedStr.ToLowerCase <> "null" Then
			'Try
				'Dim plantedDate As Long = DateTime.DateParse(datePlantedStr)
				'daysPlanted = (DateTime.Now - plantedDate) / DateTime.TicksPerDay
			'Catch
				'Log("⚠️ Invalid date format: " & datePlantedStr)
			'End Try
		'End If

		'lblDays.Text = daysPlanted & " days planted"
		'Log("📅 Planted: " & datePlantedStr & ", Harvest: " & dateToHarvestStr & ", Days: " & daysPlanted)

	'Else
		'Log("❌ Failed to load monitoring data: " & Job.ErrorMessage)
		'xui.MsgboxAsync("Error loading plant data. Please try again.", "Network Error")
	'End If

	'Job.Release
'End Sub

' ✅ Scroll
Private Sub SetupScroll
	If PanelScroll.IsInitialized Then PanelScroll.RemoveView
	ScrollView1.Panel.AddView(PanelScroll, 0, 0, ScrollView1.Width, PanelScroll.Height)
	ScrollView1.Panel.Height = PanelScroll.Height
End Sub

' ✅ Plant loader
Public Sub LoadPlant(plant As Map)
	If lblName.IsInitialized = False Or lblVariety.IsInitialized = False Or imgPlant.IsInitialized = False Then
		Log("⚠️ PlantMonitoring UI not ready.")
		Return
	End If

	lblName.Text = plant.GetDefault("Name", "Unknown Plant")
	lblVariety.Text = "Variety: " & plant.GetDefault("Variety", "N/A")

	Dim imageName As String = plant.GetDefault("images", "")
	Dim imageUrl As String
	If imageName.ToLowerCase.StartsWith("http") Then
		imageUrl = imageName
	Else
		imageUrl = "http://" & Globals.ServerIP & "/SoilMate_php_connection/Plants picture/" & imageName
	End If

	Dim job As HttpJob
	job.Initialize("plantImage", Me)
	job.Download(imageUrl)
	Wait For (job) JobDone(j As HttpJob)
	If j.Success Then
		Dim bmp As Bitmap = j.GetBitmap
		imgPlant.SetBitmap(bmp)
	Else
		Log("Error loading plant image: " & j.ErrorMessage)
		imgPlant.SetBitmap(LoadBitmapResize(File.DirAssets, "no_image.png", imgPlant.Width, imgPlant.Height, True))
	End If
	j.Release
End Sub

' 🔹 Socket connected
Sub client_Connected (Successful As Boolean)
    isConnecting = False ' Reset connection flag
    If Successful Then
        inStream.Initialize(client.InputStream)
        outStream.Initialize(client.OutputStream)
        ToastMessageShow("✅ Connected to ESP", False)
        tmr.Interval = 500 ' Fast timer for data reading
        tmr.Enabled = True
        StartScanning
    Else
        ToastMessageShow("❌ Failed to connect. Retrying in 5s...", True)
        scanActive = False
        tmr.Interval = 5000 ' Slow timer for reconnect attempts
        tmr.Enabled = True
    End If
End Sub

' 🔹 Timer read / reconnect
Private Sub tmr_Tick
    If client.IsInitialized = False Then Return

    If client.Connected Then
        ' Mode 1: Read all available data lines
        If scanActive And inStream.IsInitialized Then
            Try
                Do While inStream.Ready
                    Dim s As String = inStream.ReadLine
                    If s <> Null Then ProcessData(s)
                Loop
            Catch
                Log("tmr_tick read error: " & LastException)
                client.Close ' Close on error to trigger reconnect
            End Try
        End If
    Else
        ' Mode 2: Attempt to reconnect if not connected and not already trying
        If isConnecting = False Then
            Try
                isConnecting = True
                Log("Attempting to reconnect...")
                client.Connect(serverIP, serverPort, 5000)
            Catch
                Log("Reconnect attempt failed: " & LastException)
                isConnecting = False ' Reset on immediate failure
            End Try
        End If
    End If
End Sub

' Safe conversion function
Sub SafeParseDouble(s As String) As Double
	Try
		' Only keep digits and a single dot
		Dim clean As String = Regex.Replace("[^0-9.]", s, "")
		Dim dotUsed As Boolean = False
		Dim fixed As String = ""
		For i = 0 To clean.Length - 1
			Dim c As String = clean.CharAt(i)
			If c = "." Then
				If dotUsed = False Then
					fixed = fixed & "."
					dotUsed = True
				End If
			Else
				fixed = fixed & c
			End If
		Next
		If fixed.Length = 0 Then Return -1
		Return fixed
	Catch
		Return -1
	End Try
End Sub
' ------------------------------------------------------
' Process incoming data safely
' ------------------------------------------------------
Private Sub ProcessData(s As String)
	Try
		If s = Null Then Return
		s = s.Trim
		If s.Length = 0 Then Return

		' Ignore garbage packets
		If s.StartsWith("HTTP") Or s.Contains("<html") Or s.Contains("<!DOCTYPE") Then Return

		' Split by ; or | or line breaks
		Dim parts() As String = Regex.Split("[;|\n]", s)

		Dim mValue As Double = -1 ' Soil moisture

		For Each part As String In parts
			If part = Null Then Continue
			part = part.Trim
			If part.Length = 0 Then Continue

			Dim valStr As String = Regex.Replace("[^0-9.]", part, "")
			Dim valNum As Double = SafeParseDouble(valStr)
			If valNum = -1 Then Continue

			' ------------------ pH ------------------
			If part.ToLowerCase.Contains("ph") Then
				Dim phValue As Double = valNum
				Dim phStatus As String
				Dim phNotif As String
				Dim SoilStatus As String

				' Push Notifications
				If phValue >= 0 Then
					Dim msg As String
					If phValue < 6.0 And lastPHStatus <> "acidic" Then
						lastPHStatus = "acidic"
						msg = $"Soil pH is low at ${phValue}. Consider adding lime or dolomite to raise it gradually."$
						ShowNotification("🍋 Acidic Soil Alert", msg)
						InsertLog("🍋 Acidic Soil Alert - " & msg)
						LabelStatus.Text = "🍋 Soil is too acidic — sweet corn prefers pH 6.0–7.0."
					Else If phValue > 7.5 And lastPHStatus <> "alkaline" Then
						lastPHStatus = "alkaline"
						msg = $"Soil pH is high at ${phValue}. Add compost, sulfur, or acidic organic matter to lower it."$
						ShowNotification("⚠️ Alkaline Soil Detected", msg)
						InsertLog("⚠️ Alkaline Soil Detected - " & msg)
						LabelStatus.Text = "⚠️ Soil is alkaline — may cause nutrient deficiency (iron, zinc, manganese)."
					End If
				End If

				' pH Status
				If phValue < 7.0 Then
					phStatus = " (Acidic)"
					SoilStatus = "Plant soil is Acidic 🍋🌱"
					phNotif = "• Acidic soil can reduce availability of essential nutrients like phosphorus and calcium." & CRLF & _
                          "• Root growth may be slower, and the plant may appear stunted." & CRLF & _
                          "• Sweet corn prefers slightly acidic to neutral soil (6.0–7.0)." & CRLF & _
                          "• Consider applying lime to raise the pH gradually." & CRLF & _
                          "• Monitor plant health and soil pH after amendments to ensure optimal growth."
				Else If phValue = 7.0 Then
					phStatus = " (Neutral)"
					SoilStatus = "Plant soil is Neutral 🌿✅"
					phNotif = "• Neutral soil is ideal for sweet corn growth." & CRLF & _
                          "• Nutrient availability is balanced, promoting strong root and leaf development." & CRLF & _
                          "• Cob formation and kernel development are optimized." & CRLF & _
                          "• Minimal amendments are needed; maintain proper watering and fertility." & CRLF & _
                          "• Regularly monitor soil to maintain this optimal condition."
				Else
					phStatus = " (Alkaline)"
					SoilStatus = "Plant soil is Alkaline 🪨⚠️"
					phNotif = "• Alkaline soil can limit the availability of micronutrients like iron, manganese, and zinc." & CRLF & _
                          "• Plants may develop yellow leaves (chlorosis) and slow growth." & CRLF & _
                          "• Sweet corn prefers slightly acidic to neutral soil; high pH may reduce yield." & CRLF & _
                          "• Apply sulfur or acidic organic matter (compost) to lower pH gradually." & CRLF & _
                          "• Regularly test soil and adjust amendments to maintain optimal pH for sweet corn."
				End If

				pdlblPh.Text = "PH: " & phValue & phStatus
				SoilPhValue.Text = SoilStatus
				SoilPH.Text = phNotif

				' ------------------ Humidity ------------------
			Else If part.ToLowerCase.Contains("hum") Then
				Dim humidityValue As Double = valNum
				Dim humidStat As String, humidityStatus As String, humidityComment As String

				If humidityValue < 50 Then
					humidStat = "Too Dry"
					humidityStatus = "Too Dry 🌵"
					humidityComment = "• Low humidity can cause poor pollination and slow leaf growth." & CRLF & _
                                  "• Sweet corn may experience curled leaves and weak silks." & CRLF & _
                                  "• Increase moisture by watering and misting around plants." & CRLF & _
                                  "• Maintain around 60–70% for healthy early growth." & CRLF & _
                                  "• Ensure soil does not dry out completely."
				Else If humidityValue <= 80 Then
					humidStat = "Optimal Range"
					humidityStatus = "Optimal Range 🌽✅"
					humidityComment = "• Ideal humidity for sweet corn growth and pollination." & CRLF & _
                                  "• Ensures steady leaf development and silk fertility." & CRLF & _
                                  "• Supports pollen sticking and proper kernel formation." & CRLF & _
                                  "• Maintain consistent watering and field ventilation." & CRLF & _
                                  "• Perfect range for most growth stages (50–80%)."
				Else
					humidStat = "Too Humid"
					humidityStatus = "Too Humid 💦"
					humidityComment = "• Excessive humidity can trigger fungal or bacterial diseases." & CRLF & _
                                  "• Watch for mold or leaf blight in dense plant areas." & CRLF & _
                                  "• Improve airflow and reduce watering if soil is wet." & CRLF & _
                                  "• Humidity above 80% during silking may reduce pollination quality." & CRLF & _
                                  "• Monitor regularly to prevent pest and disease buildup."
				End If

				pdlblHumid.Text = "Humidity: " & humidityValue & "% (" & humidStat & ")"
				Humid.Text = humidityStatus
				SoilHumid.Text = humidityComment

				' ------------------ Temperature ------------------
			Else If part.ToLowerCase.Contains("temp") Then
				Dim tValue As Double = Round(valNum * 10) / 10
				Dim tepmt As String, tempStatus As String, tempComments As String

				If tValue < 15 Then
					tepmt = "Too Cold"
					tempStatus = "Too Cold – Growth severely affected ❄️"
					tempComments = "Low temperature slows germination and nutrient uptake." & CRLF & _
                               "Sweet corn may show stunted growth and pale leaves." & CRLF & _
                               "Consider using plastic mulch or protective covers to retain warmth." & CRLF & _
                               "Soil should be warmed before planting for proper germination." & CRLF & _
                               "Avoid watering during cold mornings to prevent shock."
				Else If tValue < 24 Then
					tepmt = "Cool Range"
					tempStatus = "Cool Range – Moderate growth 🌤"
					tempComments = "Corn may grow slower but can still develop normally." & CRLF & _
                               "Monitor plant height and tassel development closely." & CRLF & _
                               "Maintain consistent soil moisture to aid root function." & CRLF & _
                               "Avoid over-irrigation as water use is lower in cooler temps." & CRLF & _
                               "Ideal for early growth but warmer days will improve yield."
				Else If tValue <= 30 Then
					tepmt = "Optimal Range"
					tempStatus = "Optimal Range – Best growth condition 🌽✅"
					tempComments = "Excellent temperature for photosynthesis and cob formation." & CRLF & _
                               "Ensures strong pollination and uniform kernel development." & CRLF & _
                               "Maintain steady irrigation (60–80% moisture level)." & CRLF & _
                               "Sweet corn will achieve its best yield in this range." & CRLF & _
                               "Avoid sudden temperature drops to maintain consistency."
				Else If tValue <= 35 Then
					tepmt = "Too Warm"
					tempStatus = "Too Warm – Monitor closely ☀️"
					tempComments = "High temperature speeds evaporation and plant water loss." & CRLF & _
                               "Silks may dry early, reducing pollination success." & CRLF & _
                               "Increase watering frequency slightly during midday heat." & CRLF & _
                               "Provide light shading or mulch to reduce soil heat." & CRLF & _
                               "Ensure good airflow to avoid heat buildup."
				Else
					tepmt = "Heat Stress"
					tempStatus = "Heat Stress – Harmful to Sweet Corn 🔥"
					tempComments = "Extreme heat may cause pollen sterility and silk burn." & CRLF & _
                               "Kernel filling and cob size can drop significantly." & CRLF & _
                               "Water early morning or late afternoon to reduce heat impact." & CRLF & _
                               "Mulch and shading can help cool the soil surface." & CRLF & _
                               "Avoid fertilizer application during peak heat."
				End If

				pdlblTemp.Text = "Temperature: " & tValue & "°C  (" & tepmt & ")"
				SoilTem.Text = tempComments
				Tempt.Text = tempStatus

				' ------------------ Soil Moisture ------------------
			Else If part.ToLowerCase.Contains("moist") Then
				mValue = valNum
				Dim moistStat As String, moistStatus As String, moistComments As String

				' Push Notification Logic
				If mValue >= 0 Then
					If mValue < 30 And lastMoistureStatus = True Then
						lastMoistureStatus = False
						Dim msg As String = $"Soil is only ${mValue}% — your plant needs water badly!"$
						ShowNotification("💧 Low Soil Moisture", msg)
						LabelStatus.Text = "💧 Too dry – your plant needs water badly."
						InsertLog("💧 Low Soil Moisture - " & msg)
					Else If mValue > 50 And lastMoistureStatus = False Then
						lastMoistureStatus = True
						Dim msg As String = $"Moisture back to normal at ${mValue}% — your plant is in good condition now."$
						ShowNotification("✅ Soil Moisture is Good", msg)
						LabelStatus.Text = "💧✅ Soil moisture is good. Don’t forget to water regularly."
						InsertLog("✅ Soil Moisture Restored - " & msg)
					End If
				End If

				' Moisture Status
				If mValue < 30 Then
					moistStat = "Too dry"
					moistStatus = "Too dry – your plant needs water badly 💧"
					moistComments = "• Soil is extremely dry and cracks may appear." & CRLF & _
                                "• Root hairs die and nutrient absorption stops." & CRLF & _
                                "• Leaves curl, turn brown, and dry from the tips." & CRLF & _
                                "• Growth halts and plant becomes stressed quickly." & CRLF & _
                                "• Water immediately to restore root function."
				Else If mValue < 50 Then
					moistStat = "Soil is dry"
					moistStatus = "Too dry – water immediately 🚨"
					moistComments = "• Soil moisture is below the ideal range." & CRLF & _
                                "• Sweet corn may show leaf wilting in midday heat." & CRLF & _
                                "• Pollination and kernel filling can be affected." & CRLF & _
                                "• Nutrient transport through xylem slows down." & CRLF & _
                                "• Apply consistent watering to recover balance."
				Else If mValue < 65 Then
					moistStat = "Slightly dry"
					moistStatus = "Slightly dry – monitor closely 🌤"
					moistComments = "• Moisture level is acceptable but dropping." & CRLF & _
                                "• Roots still active but upper soil begins to dry." & CRLF & _
                                "• Slight stress may delay cob development." & CRLF & _
                                "• Good for early growth but not ideal for tasseling." & CRLF & _
                                "• Check soil daily and prepare to irrigate soon."
				Else If mValue <= 80 Then
					moistStat = "Optimal moisture"
					moistStatus = "Optimal moisture for Sweet Corn 🌽"
					moistComments = "• Ideal range for vigorous root and leaf growth." & CRLF & _
                                "• Ensures proper nutrient uptake and photosynthesis." & CRLF & _
                                "• Promotes healthy cob and kernel formation." & CRLF & _
                                "• Soil structure remains aerated and balanced." & CRLF & _
                                "• Maintain this level for high yield and quality."
				Else
					moistStat = "Too wet️"
					moistStatus = "Too wet – reduce watering ⚠️"
					moistComments = "• Soil is waterlogged and roots lack oxygen." & CRLF & _
                                "• May cause root rot and fungal infections." & CRLF & _
                                "• Nutrient leaching can reduce plant nutrition." & CRLF & _
                                "• Growth slows and leaves may turn pale green." & CRLF & _
                                "• Improve drainage or delay next watering."
				End If

				lblMoist.Text = "Soil Moisture: " & mValue & "% " & CRLF & CRLF & moistStat
				SoilMoist.Text = moistStatus
				SoilMoistNotif.Text = moistComments

			End If
		Next
	Catch
		Log("ProcessData Error: " & LastException)
	End Try
End Sub


Private Sub GetValueOnly(s As String) As String
	If s = Null Then Return ""
	s = s.Trim
	If s.Length = 0 Then Return ""

	' Remove all non-numeric characters
	Dim cleaned As String = Regex.Replace("[^0-9\.\-]", s, "")
	If cleaned = Null Then cleaned = ""
	Return cleaned
End Sub



Private Sub InsertLog(msg As String)
	Dim j As HttpJob
	j.Initialize("InsertLog", Me)
	j.PostMultipart("http://" & Globals.ServerIP & "/SoilMate_php_connection/Save_Logs.php", _
        CreateMap("user_id": Globals.CurrentUser, "message": msg), Null)
End Sub


' 🔹 In-app notification (from PLdash)
Private Sub ShowInAppNotification(Params() As Object)
	Dim title As String = Params(0)
	Dim message As String = Params(1)
	ToastMessageShow(title & ": " & message, True)
End Sub

Private Sub ShowNotification(Title As String, Message As String)
	Try
		Dim notif As Notification
		notif.Initialize
		notif.Icon = "icon"
		notif.Sound = True
		notif.Light = True
		notif.Vibrate = True
		notif.SetInfo(Title, Message, Main)
		notif.Notify(Rnd(1000, 999999))
		Log($"Notificatio sent: ${Title}"$)

	Catch
		Log("Notification error: " & LastException)
	End Try
End Sub

' 🔹 Start scan
Private Sub StartScanning
	scanActive = True
	tmr.Enabled = True

	Try
		If outStream.IsInitialized Then
			outStream.WriteLine("STARTSCAN")
			outStream.Flush
		End If
	Catch
		Log("Failed to send command to ESP: " & LastException)
	End Try
End Sub

' 🔹 Manual scan button
Private Sub mstsens_Click
	StartScanning
	xui.MsgboxAsync("Manual soil scanning started...", "SoilMate")
End Sub

' 🔹 Back button
Private Sub backbtn_Click
	B4XPages.ShowPage("home")
	'scanActive = False
	'tmr.Enabled = False
	'If outStream.IsInitialized Then
	'outStream.WriteLine("STOPSCAN")
	'outStream.Flush
	'End If
	'pdlblPh.Text = "PH: --"
	'pdlblHumid.Text = "Humidity: --"
	'pdlblTemp.Text = "Temperature: --"
	'lblMoist.Text = "Soil Moisture: --"
End Sub

' 🔹 Home button
Private Sub Home_Click
	B4XPages.ShowPage("home")
End Sub

' 🔹 Weather button
Private Sub btnweds_Click
	B4XPages.ShowPage("MainWeatherPage")
End Sub

Sub client_Disconnected
    Log("ESP8266 disconnected, retrying in 5s...")
    scanActive = False
    tmr.Interval = 5000 ' 5-second reconnect delay
    tmr.Enabled = True
End Sub